use std::future::pending;
use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::path::Path;

use base64::Engine as _;
use base64::engine::general_purpose::STANDARD as BASE64;
use boringtun::noise::{Tunn, TunnResult};
use boringtun::x25519::{PublicKey, StaticSecret};
use rand_core::OsRng;
use serde::{Deserialize, Serialize};
use tokio::net::UdpSocket;
use tokio::sync::{mpsc, watch};
use tokio::task::JoinHandle;
use tokio::time::{Duration, Instant, interval};

use crate::fsutil::write_private_file;
use crate::logger::log_info;

pub const DEFAULT_WG_PORT: u16 = 51_820;
const CLIENT_TUN_IP: [u8; 4] = [10, 7, 0, 2];
const DEVICE_TUN_IP: [u8; 4] = [10, 7, 0, 1];
const MAX_PACKET: usize = 65_536;

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct WgKeyBundle {
    pub server_private_b64: String,
    pub server_public_b64: String,
    pub client_private_b64: String,
    pub client_public_b64: String,
}

impl WgKeyBundle {
    pub fn generate() -> Self {
        let server_priv = StaticSecret::random_from_rng(OsRng);
        let server_pub = PublicKey::from(&server_priv);
        let client_priv = StaticSecret::random_from_rng(OsRng);
        let client_pub = PublicKey::from(&client_priv);

        Self {
            server_private_b64: BASE64.encode(server_priv.to_bytes()),
            server_public_b64: BASE64.encode(server_pub.as_bytes()),
            client_private_b64: BASE64.encode(client_priv.to_bytes()),
            client_public_b64: BASE64.encode(client_pub.as_bytes()),
        }
    }

    pub fn load_or_generate(data_dir: &Path) -> Result<Self, String> {
        let path = data_dir.join("wg_keys.json");
        if path.exists() {
            if let Ok(raw) = std::fs::read_to_string(&path) {
                if let Ok(parsed) = serde_json::from_str::<Self>(&raw) {
                    if parsed.decode_server_private().is_ok()
                        && parsed.decode_client_public().is_ok()
                    {
                        return Ok(parsed);
                    }
                }
            }
        }

        let bundle = Self::generate();
        let json = serde_json::to_string_pretty(&bundle)
            .map_err(|e| format!("failed to serialize WireGuard keys: {e}"))?;
        write_private_file(&path, json.as_bytes())
            .map_err(|e| format!("failed to persist WireGuard keys: {e}"))?;
        Ok(bundle)
    }

    pub fn decode_server_private(&self) -> Result<StaticSecret, String> {
        decode_secret(&self.server_private_b64)
    }

    pub fn decode_client_public(&self) -> Result<PublicKey, String> {
        decode_public(&self.client_public_b64)
    }

    #[cfg(test)]
    pub fn decode_client_private(&self) -> Result<StaticSecret, String> {
        decode_secret(&self.client_private_b64)
    }

    #[cfg(test)]
    pub fn decode_server_public(&self) -> Result<PublicKey, String> {
        decode_public(&self.server_public_b64)
    }

    pub fn render_client_conf_for(&self, port: u16, device_ip: &str) -> String {
        let (client, device) = derive_tunnel_pair(device_ip);
        let client_ip = Ipv4Addr::from(client);
        let device_v4 = Ipv4Addr::from(device);
        format!(
            "[Interface]\nPrivateKey = {}\nAddress = {client_ip}/30\nMTU = 1280\n\n[Peer]\nPublicKey = {}\nAllowedIPs = {device_v4}/32\nEndpoint = 127.0.0.1:{port}\nPersistentKeepalive = 25\n",
            self.client_private_b64, self.server_public_b64
        )
    }

    pub fn render_client_conf(&self, port: u16) -> String {
        self.render_client_conf_for(port, "10.7.0.1")
    }
}

/// Renders a standalone, zero-proxy Mihomo YAML configuration for Clash Mi on iOS
/// using `tun.loopback-address` so only `device_ip/32` enters the TUN and reflects
/// locally without a remote proxy server or in-app UDP reflector.
pub fn render_clash_mi_loopback_yaml(device_ip: &str) -> String {
    let (client, device) = derive_tunnel_pair(device_ip);
    let client_ip = Ipv4Addr::from(client);
    let device_v4 = Ipv4Addr::from(device);
    let lines = [
        "mode: rule".to_string(),
        "log-level: warning".to_string(),
        "ipv6: false".to_string(),
        "dns:".to_string(),
        "  enable: false".to_string(),
        "tun:".to_string(),
        "  enable: true".to_string(),
        "  stack: gvisor".to_string(),
        "  auto-route: true".to_string(),
        "  auto-detect-interface: false".to_string(),
        "  inet4-address:".to_string(),
        format!("    - {client_ip}/30"),
        "  route-address:".to_string(),
        format!("    - {device_v4}/32"),
        "  loopback-address:".to_string(),
        format!("    - {device_v4}"),
        "proxies:".to_string(),
        "  - name: Local-Stub".to_string(),
        "    type: socks5".to_string(),
        "    server: 127.0.0.1".to_string(),
        "    port: 1080".to_string(),
        "proxy-groups:".to_string(),
        "  - name: PinLock".to_string(),
        "    type: select".to_string(),
        "    proxies:".to_string(),
        "      - DIRECT".to_string(),
        "rules:".to_string(),
        format!("  - IP-CIDR,{device_v4}/32,DIRECT,no-resolve"),
        "  - MATCH,DIRECT".to_string(),
    ];
    let mut out = lines.join("\n");
    out.push('\n');
    out
}

/// Derives a `/30` client and device IPv4 pair from `device_ip`.
/// Falls back to `10.7.0.2 <-> 10.7.0.1` if `device_ip` is not a valid IPv4 address.
pub fn derive_tunnel_pair(device_ip: &str) -> ([u8; 4], [u8; 4]) {
    let Ok(IpAddr::V4(v4)) = device_ip.trim().parse::<IpAddr>() else {
        return (CLIENT_TUN_IP, DEVICE_TUN_IP);
    };
    let octets = v4.octets();
    let client_last = match octets[3] {
        1 => 2,
        2 => 1,
        n if n < 254 => n + 1,
        n => n - 1,
    };
    ([octets[0], octets[1], octets[2], client_last], octets)
}

fn decode_secret(b64: &str) -> Result<StaticSecret, String> {
    let bytes = BASE64
        .decode(b64.trim())
        .map_err(|e| format!("invalid base64 key: {e}"))?;
    let arr: [u8; 32] = bytes
        .try_into()
        .map_err(|_| "expected 32-byte x25519 private key".to_string())?;
    Ok(StaticSecret::from(arr))
}

fn decode_public(b64: &str) -> Result<PublicKey, String> {
    let bytes = BASE64
        .decode(b64.trim())
        .map_err(|e| format!("invalid base64 public key: {e}"))?;
    let arr: [u8; 32] = bytes
        .try_into()
        .map_err(|_| "expected 32-byte x25519 public key".to_string())?;
    Ok(PublicKey::from(arr))
}

/// Reflects an IPv4 packet between `client_ip` (VPN client) and `device_ip` (virtual peer)
/// back onto the same iOS device so the local WireGuard TUN loops packets directly
/// to iOS's own lockdownd / CoreDeviceProxy / RemotePairing daemon.
///
/// Swapping source and destination IPv4 addresses preserves both the IPv4 header
/// checksum and TCP/UDP pseudo-header checksum because 16-bit 1's-complement
/// addition is commutative.
pub fn reflect_ipv4_packet_for(pkt: &mut [u8], client_ip: [u8; 4], device_ip: [u8; 4]) -> bool {
    if pkt.len() < 20 {
        return false;
    }
    let version = pkt[0] >> 4;
    let ihl = pkt[0] & 0x0F;
    if version != 4 || ihl < 5 || pkt.len() < (ihl as usize) * 4 {
        return false;
    }

    let src: [u8; 4] = pkt[12..16].try_into().unwrap();
    let dst: [u8; 4] = pkt[16..20].try_into().unwrap();

    let is_loop_pair = (src == client_ip && dst == device_ip)
        || (src == device_ip && dst == client_ip);
    if !is_loop_pair {
        return false;
    }

    pkt[12..16].copy_from_slice(&dst);
    pkt[16..20].copy_from_slice(&src);
    true
}

pub fn reflect_ipv4_packet(pkt: &mut [u8]) -> bool {
    reflect_ipv4_packet_for(pkt, CLIENT_TUN_IP, DEVICE_TUN_IP)
}

#[derive(Copy, Clone, Debug, PartialEq, Eq)]
struct PeerEndpoint {
    addr: SocketAddr,
    is_v6: bool,
}

struct ReflectorCtx {
    keys: WgKeyBundle,
    tunn: Tunn,
    client_ip: [u8; 4],
    device_ip: [u8; 4],
    dec_buf: Vec<u8>,
    enc_buf: Vec<u8>,
    last_peer: Option<PeerEndpoint>,
    last_rx_at: Instant,
    last_handshake_log: Option<Instant>,
    last_err_log: Option<Instant>,
    last_drop_log: Option<Instant>,
    logged_reflect: bool,
    consecutive_tunn_errs: u32,
}

impl ReflectorCtx {
    /// Records `peer` as the live WireGuard client. Only called after boringtun has
    /// authenticated the datagram, so an unauthenticated local sender cannot redirect
    /// keepalives/handshakes or make a dead session look alive.
    fn note_authenticated_peer(&mut self, peer: PeerEndpoint) {
        self.last_rx_at = Instant::now();
        if self.last_peer != Some(peer) {
            self.last_handshake_log = None;
            self.last_peer = Some(peer);
        }
    }
}

fn should_log(last_at: &mut Option<Instant>, cooldown_secs: u64) -> bool {
    let now = Instant::now();
    if last_at.is_none_or(|prev| now.duration_since(prev) >= Duration::from_secs(cooldown_secs)) {
        *last_at = Some(now);
        true
    } else {
        false
    }
}

async fn send_to_peer(
    socket_v4: &UdpSocket,
    socket_v6: Option<&UdpSocket>,
    target: PeerEndpoint,
    data: &[u8],
) {
    if target.is_v6 {
        if let Some(s6) = socket_v6 {
            let _ = s6.send_to(data, target.addr).await;
        }
    } else {
        let _ = socket_v4.send_to(data, target.addr).await;
    }
}

async fn recv_optional_v6(
    sock: Option<&UdpSocket>,
    buf: &mut [u8],
) -> std::io::Result<(usize, SocketAddr)> {
    match sock {
        Some(s) => s.recv_from(buf).await,
        None => pending().await,
    }
}

pub struct WgReflectorHandle {
    pub port: u16,
    pub device_ip: [u8; 4],
    pub client_ip: [u8; 4],
    shutdown_tx: watch::Sender<bool>,
    wake_tx: mpsc::UnboundedSender<()>,
    task: Option<JoinHandle<()>>,
}

impl WgReflectorHandle {
    pub async fn start(keys: WgKeyBundle, bind_port: u16) -> Result<Self, String> {
        Self::start_for(keys, bind_port, "10.7.0.1").await
    }

    pub async fn start_for(
        keys: WgKeyBundle,
        bind_port: u16,
        device_ip_str: &str,
    ) -> Result<Self, String> {
        let (client_ip, device_ip) = derive_tunnel_pair(device_ip_str);
        let server_priv = keys.decode_server_private()?;
        let client_pub = keys.decode_client_public()?;
        let tunn = Tunn::new(server_priv, client_pub, None, Some(25), 0, None);

        let socket_v4 = UdpSocket::bind(("127.0.0.1", bind_port))
            .await
            .map_err(|e| format!("failed to bind WireGuard loopback UDP 127.0.0.1:{bind_port}: {e}"))?;
        let actual_port = socket_v4
            .local_addr()
            .map_err(|e| format!("failed to read WireGuard socket address: {e}"))?
            .port();
        let socket_v6 = UdpSocket::bind(("::1", actual_port)).await.ok();

        let (shutdown_tx, mut shutdown_rx) = watch::channel(false);
        let (wake_tx, mut wake_rx) = mpsc::unbounded_channel();
        log_info(format!(
            "WireGuard loopback reflector listening on 127.0.0.1:{actual_port} ({} <-> {})",
            Ipv4Addr::from(client_ip),
            Ipv4Addr::from(device_ip)
        ));
        if socket_v6.is_some() {
            log_info(format!(
                "WireGuard loopback reflector also listening on [::1]:{actual_port}"
            ));
        }

        let mut ctx = ReflectorCtx {
            keys,
            tunn,
            client_ip,
            device_ip,
            dec_buf: vec![0u8; MAX_PACKET],
            enc_buf: vec![0u8; MAX_PACKET],
            last_peer: None,
            last_rx_at: Instant::now(),
            last_handshake_log: None,
            last_err_log: None,
            last_drop_log: None,
            logged_reflect: false,
            consecutive_tunn_errs: 0,
        };

        let task = tokio::spawn(async move {
            let mut rx_buf_v4 = vec![0u8; MAX_PACKET];
            let mut rx_buf_v6 = vec![0u8; MAX_PACKET];
            let mut ticker = interval(Duration::from_millis(250));

            loop {
                tokio::select! {
                    _ = shutdown_rx.changed() => {
                        if *shutdown_rx.borrow() {
                            break;
                        }
                    }
                    wake = wake_rx.recv() => {
                        let Some(()) = wake else {
                            continue;
                        };
                        while wake_rx.try_recv().is_ok() {}
                        if let Some(peer) = ctx.last_peer {
                            let silence = ctx.last_rx_at.elapsed();
                            if silence >= Duration::from_secs(15) {
                                let mut sent = false;
                                if let TunnResult::WriteToNetwork(out) = ctx.tunn.update_timers(&mut ctx.enc_buf) {
                                    send_to_peer(&socket_v4, socket_v6.as_ref(), peer, out).await;
                                    sent = true;
                                }
                                if !sent && silence >= Duration::from_secs(150) {
                                    if let TunnResult::WriteToNetwork(init) =
                                        ctx.tunn.format_handshake_initiation(&mut ctx.enc_buf, true)
                                    {
                                        send_to_peer(&socket_v4, socket_v6.as_ref(), peer, init).await;
                                        log_info(format!(
                                            "Nudged stale WireGuard peer {} after {}s silence",
                                            peer.addr,
                                            silence.as_secs()
                                        ));
                                    }
                                }
                            }
                        }
                    }
                    _ = ticker.tick() => {
                        if let Some(peer) = ctx.last_peer {
                            if let TunnResult::WriteToNetwork(out) = ctx.tunn.update_timers(&mut ctx.enc_buf) {
                                send_to_peer(&socket_v4, socket_v6.as_ref(), peer, out).await;
                            }
                        }
                    }
                    recv = socket_v4.recv_from(&mut rx_buf_v4) => {
                        let Ok((n, peer_addr)) = recv else {
                            continue;
                        };
                        let peer = PeerEndpoint { addr: peer_addr, is_v6: false };
                        handle_udp_datagram(
                            &mut ctx,
                            &socket_v4,
                            socket_v6.as_ref(),
                            peer,
                            &rx_buf_v4[..n],
                            true,
                        ).await;
                    }
                    recv = recv_optional_v6(socket_v6.as_ref(), &mut rx_buf_v6) => {
                        let Ok((n, peer_addr)) = recv else {
                            continue;
                        };
                        let peer = PeerEndpoint { addr: peer_addr, is_v6: true };
                        handle_udp_datagram(
                            &mut ctx,
                            &socket_v4,
                            socket_v6.as_ref(),
                            peer,
                            &rx_buf_v6[..n],
                            true,
                        ).await;
                    }
                }
            }
            log_info("WireGuard loopback reflector stopped");
        });

        Ok(Self {
            port: actual_port,
            device_ip,
            client_ip,
            shutdown_tx,
            wake_tx,
            task: Some(task),
        })
    }

    pub fn nudge(&self) {
        let _ = self.wake_tx.send(());
    }

    pub async fn stop(mut self) {
        let _ = self.shutdown_tx.send(true);
        if let Some(task) = self.task.take() {
            let _ = task.await;
        }
    }
}

impl Drop for WgReflectorHandle {
    fn drop(&mut self) {
        let _ = self.shutdown_tx.send(true);
        if let Some(task) = self.task.take() {
            task.abort();
        }
    }
}

async fn handle_udp_datagram(
    ctx: &mut ReflectorCtx,
    socket_v4: &UdpSocket,
    socket_v6: Option<&UdpSocket>,
    peer: PeerEndpoint,
    datagram: &[u8],
    allow_recreate: bool,
) {
    let src_ip: Option<IpAddr> = Some(peer.addr.ip());
    match ctx.tunn.decapsulate(src_ip, datagram, &mut ctx.dec_buf) {
        TunnResult::WriteToNetwork(out) => {
            ctx.consecutive_tunn_errs = 0;
            // `out` borrows `ctx.dec_buf`, so update the peer fields directly (disjoint borrows).
            ctx.last_rx_at = Instant::now();
            if ctx.last_peer != Some(peer) {
                ctx.last_handshake_log = None;
                ctx.last_peer = Some(peer);
            }
            if should_log(&mut ctx.last_handshake_log, 30) {
                log_info(format!("WireGuard handshake active with peer {}", peer.addr));
            }
            send_to_peer(socket_v4, socket_v6, peer, out).await;
            flush_queued(socket_v4, socket_v6, &mut ctx.tunn, peer, &mut ctx.enc_buf).await;
        }
        TunnResult::WriteToTunnelV4(ip_pkt, _) => {
            ctx.consecutive_tunn_errs = 0;
            ctx.last_rx_at = Instant::now();
            if ctx.last_peer != Some(peer) {
                ctx.last_handshake_log = None;
                ctx.last_peer = Some(peer);
            }
            if reflect_ipv4_packet_for(ip_pkt, ctx.client_ip, ctx.device_ip) {
                if !ctx.logged_reflect {
                    ctx.logged_reflect = true;
                    log_info(format!(
                        "WireGuard loopback reflecting {} <-> {} traffic",
                        Ipv4Addr::from(ctx.client_ip),
                        Ipv4Addr::from(ctx.device_ip)
                    ));
                }
                // `ip_pkt` borrows `ctx.dec_buf`; `tunn`/`enc_buf` are disjoint fields,
                // so the packet can be re-encrypted in place without a heap copy.
                if let TunnResult::WriteToNetwork(out) = ctx.tunn.encapsulate(ip_pkt, &mut ctx.enc_buf) {
                    send_to_peer(socket_v4, socket_v6, peer, out).await;
                }
            } else if ip_pkt.len() >= 20 && should_log(&mut ctx.last_drop_log, 5) {
                let src = Ipv4Addr::new(ip_pkt[12], ip_pkt[13], ip_pkt[14], ip_pkt[15]);
                let dst = Ipv4Addr::new(ip_pkt[16], ip_pkt[17], ip_pkt[18], ip_pkt[19]);
                log_info(format!(
                    "WireGuard dropped non-loopback IPv4 packet {src} -> {dst} (expected {} <-> {})",
                    Ipv4Addr::from(ctx.client_ip),
                    Ipv4Addr::from(ctx.device_ip)
                ));
            }
        }
        TunnResult::WriteToTunnelV6(_, _) => {
            ctx.note_authenticated_peer(peer);
            if should_log(&mut ctx.last_drop_log, 5) {
                log_info("WireGuard ignored IPv6 tunnel packet (IPv4 loopback expected)");
            }
        }
        // Authenticated keepalive / cookie reply.
        TunnResult::Done => ctx.note_authenticated_peer(peer),
        TunnResult::Err(err) => {
            ctx.consecutive_tunn_errs = ctx.consecutive_tunn_errs.saturating_add(1);
            if should_log(&mut ctx.last_err_log, 5) {
                log_info(format!(
                    "WireGuard decrypt/session error from {}: {err:?}",
                    peer.addr
                ));
            }
            if allow_recreate && ctx.consecutive_tunn_errs >= 2 {
                if let (Ok(server_priv), Ok(client_pub)) = (
                    ctx.keys.decode_server_private(),
                    ctx.keys.decode_client_public(),
                ) {
                    ctx.tunn = Tunn::new(server_priv, client_pub, None, Some(25), 0, None);
                    ctx.consecutive_tunn_errs = 0;
                    ctx.last_handshake_log = None;
                    log_info(format!(
                        "Reset stale WireGuard session for {} after consecutive errors",
                        peer.addr
                    ));
                    Box::pin(handle_udp_datagram(
                        ctx, socket_v4, socket_v6, peer, datagram, false,
                    ))
                    .await;
                }
            } else if !allow_recreate {
                if let TunnResult::WriteToNetwork(init) =
                    ctx.tunn.format_handshake_initiation(&mut ctx.enc_buf, false)
                {
                    send_to_peer(socket_v4, socket_v6, peer, init).await;
                }
            }
        }
    }
}

async fn flush_queued(
    socket_v4: &UdpSocket,
    socket_v6: Option<&UdpSocket>,
    tunn: &mut Tunn,
    peer: PeerEndpoint,
    enc_buf: &mut [u8],
) {
    for _ in 0..32 {
        match tunn.decapsulate(None, &[], enc_buf) {
            TunnResult::WriteToNetwork(out) => {
                send_to_peer(socket_v4, socket_v6, peer, out).await;
            }
            _ => break,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ipv4_checksum(header: &[u8]) -> u16 {
        let mut sum: u32 = 0;
        for i in (0..header.len()).step_by(2) {
            if i == 10 {
                continue;
            }
            let word = u16::from_be_bytes([header[i], header[i + 1]]);
            sum += word as u32;
        }
        while (sum >> 16) != 0 {
            sum = (sum & 0xFFFF) + (sum >> 16);
        }
        !(sum as u16)
    }

    fn make_ipv4_tcp_syn(src: [u8; 4], dst: [u8; 4]) -> Vec<u8> {
        let mut pkt = vec![0u8; 40];
        pkt[0] = 0x45; // IPv4, IHL=5 (20 bytes)
        pkt[2..4].copy_from_slice(&(40u16).to_be_bytes());
        pkt[8] = 64; // TTL
        pkt[9] = 6; // TCP
        pkt[12..16].copy_from_slice(&src);
        pkt[16..20].copy_from_slice(&dst);
        let csum = ipv4_checksum(&pkt[0..20]);
        pkt[10..12].copy_from_slice(&csum.to_be_bytes());

        // Minimal 20-byte TCP SYN header (ports 50000 -> 62078)
        pkt[20..22].copy_from_slice(&50000u16.to_be_bytes());
        pkt[22..24].copy_from_slice(&62078u16.to_be_bytes());
        pkt[32] = 0x50; // data offset = 5
        pkt[33] = 0x02; // SYN
        pkt
    }

    #[test]
    fn keypair_and_conf_generation() {
        let bundle = WgKeyBundle::generate();
        assert!(bundle.decode_server_private().is_ok());
        assert!(bundle.decode_client_public().is_ok());
        let conf = bundle.render_client_conf(51820);
        assert!(conf.contains("Address = 10.7.0.2/30"));
        assert!(conf.contains("MTU = 1280"));
        assert!(conf.contains("AllowedIPs = 10.7.0.1/32"));
        assert!(conf.contains("Endpoint = 127.0.0.1:51820"));
        assert!(conf.contains(&bundle.client_private_b64));
        assert!(conf.contains(&bundle.server_public_b64));
    }

    #[test]
    fn derive_tunnel_pair_and_custom_subnet_reflection() {
        assert_eq!(derive_tunnel_pair("10.7.0.1"), ([10, 7, 0, 2], [10, 7, 0, 1]));
        assert_eq!(derive_tunnel_pair("198.18.0.1"), ([198, 18, 0, 2], [198, 18, 0, 1]));
        assert_eq!(derive_tunnel_pair("198.18.0.2"), ([198, 18, 0, 1], [198, 18, 0, 2]));
        assert_eq!(derive_tunnel_pair("198.19.0.1"), ([198, 19, 0, 2], [198, 19, 0, 1]));
        assert_eq!(derive_tunnel_pair("invalid"), ([10, 7, 0, 2], [10, 7, 0, 1]));

        let bundle = WgKeyBundle::generate();
        let conf = bundle.render_client_conf_for(51820, "198.19.0.1");
        assert!(conf.contains("Address = 198.19.0.2/30"));
        assert!(conf.contains("MTU = 1280"));
        assert!(conf.contains("AllowedIPs = 198.19.0.1/32"));

        let mut pkt = make_ipv4_tcp_syn([198, 19, 0, 2], [198, 19, 0, 1]);
        let before_csum = u16::from_be_bytes([pkt[10], pkt[11]]);
        assert!(reflect_ipv4_packet_for(&mut pkt, [198, 19, 0, 2], [198, 19, 0, 1]));
        assert_eq!(&pkt[12..16], &[198, 19, 0, 1]);
        assert_eq!(&pkt[16..20], &[198, 19, 0, 2]);
        assert_eq!(ipv4_checksum(&pkt[0..20]), before_csum);
    }

    #[test]
    fn clash_mi_yaml_generation_and_subnets() {
        let standard = render_clash_mi_loopback_yaml("10.7.0.1");
        assert!(standard.starts_with("mode: rule\n"));
        assert!(!standard.contains('\t'));
        assert!(!standard.contains('"'));
        assert!(standard.contains("    - 10.7.0.2/30\n"));
        assert!(standard.contains("    - 10.7.0.1/32\n"));
        assert!(standard.contains("    - 10.7.0.1\n"));
        assert!(standard.contains("proxies:\n  - name: Local-Stub\n"));
        assert!(standard.contains("  - IP-CIDR,10.7.0.1/32,DIRECT,no-resolve\n"));
        assert!(standard.contains("  - MATCH,DIRECT\n"));

        let safe = render_clash_mi_loopback_yaml("198.19.0.1");
        assert!(safe.contains("    - 198.19.0.2/30\n"));
        assert!(safe.contains("    - 198.19.0.1/32\n"));
        assert!(safe.contains("    - 198.19.0.1\n"));
        assert!(safe.contains("  - IP-CIDR,198.19.0.1/32,DIRECT,no-resolve\n"));

        let fallback = render_clash_mi_loopback_yaml("invalid");
        assert!(fallback.contains("    - 10.7.0.2/30\n"));
        assert!(fallback.contains("    - 10.7.0.1/32\n"));
    }

    #[test]
    fn ipv4_swap_and_checksum_invariance() {
        let mut pkt = make_ipv4_tcp_syn([10, 7, 0, 2], [10, 7, 0, 1]);
        let before_csum = u16::from_be_bytes([pkt[10], pkt[11]]);
        assert!(reflect_ipv4_packet(&mut pkt));
        assert_eq!(&pkt[12..16], &[10, 7, 0, 1]);
        assert_eq!(&pkt[16..20], &[10, 7, 0, 2]);
        assert_eq!(ipv4_checksum(&pkt[0..20]), before_csum);

        let mut foreign = make_ipv4_tcp_syn([192, 168, 1, 10], [8, 8, 8, 8]);
        assert!(!reflect_ipv4_packet(&mut foreign));
    }

    #[tokio::test]
    async fn end_to_end_boringtun_reflector_roundtrip() {
        let bundle = WgKeyBundle::generate();
        let reflector = WgReflectorHandle::start(bundle.clone(), 0)
            .await
            .expect("reflector failed to bind");
        let server_addr: SocketAddr = format!("127.0.0.1:{}", reflector.port).parse().unwrap();

        let mut client_tunn = Tunn::new(
            bundle.decode_client_private().unwrap(),
            bundle.decode_server_public().unwrap(),
            None,
            None,
            1,
            None,
        );
        let client_sock = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let mut enc_buf = vec![0u8; 2048];
        let mut dec_buf = vec![0u8; 2048];
        let mut rx_buf = vec![0u8; 2048];

        // 1. Handshake init -> response
        if let TunnResult::WriteToNetwork(init) =
            client_tunn.format_handshake_initiation(&mut enc_buf, false)
        {
            client_sock.send_to(init, server_addr).await.unwrap();
        } else {
            panic!("expected HandshakeInit");
        }

        let (n, _) = tokio::time::timeout(Duration::from_secs(2), client_sock.recv_from(&mut rx_buf))
            .await
            .expect("handshake response timed out")
            .unwrap();
        if let TunnResult::WriteToNetwork(keepalive) =
            client_tunn.decapsulate(None, &rx_buf[..n], &mut dec_buf)
        {
            client_sock.send_to(keepalive, server_addr).await.unwrap();
        } else {
            panic!("expected keepalive after HandshakeResponse");
        }

        // 2. Send IPv4 TCP SYN 10.7.0.2 -> 10.7.0.1 and expect reflected 10.7.0.1 -> 10.7.0.2
        let outbound = make_ipv4_tcp_syn([10, 7, 0, 2], [10, 7, 0, 1]);
        if let TunnResult::WriteToNetwork(wire) = client_tunn.encapsulate(&outbound, &mut enc_buf) {
            client_sock.send_to(wire, server_addr).await.unwrap();
        } else {
            panic!("expected WriteToNetwork");
        }

        let (n, _) = tokio::time::timeout(Duration::from_secs(2), client_sock.recv_from(&mut rx_buf))
            .await
            .expect("reflected packet timed out")
            .unwrap();
        match client_tunn.decapsulate(None, &rx_buf[..n], &mut dec_buf) {
            TunnResult::WriteToTunnelV4(reflected, src_ip) => {
                assert_eq!(src_ip, std::net::Ipv4Addr::new(10, 7, 0, 1));
                assert_eq!(&reflected[12..16], &[10, 7, 0, 1]);
                assert_eq!(&reflected[16..20], &[10, 7, 0, 2]);
                assert_eq!(&reflected[20..40], &outbound[20..40]);
            }
            other => panic!("unexpected decapsulate result: {other:?}"),
        }

        reflector.stop().await;
    }

    #[tokio::test]
    async fn boringtun_reflector_recovers_after_client_reconnect_from_new_port() {
        let bundle = WgKeyBundle::generate();
        let reflector = WgReflectorHandle::start(bundle.clone(), 0)
            .await
            .expect("reflector failed to bind");
        let server_addr: SocketAddr = format!("127.0.0.1:{}", reflector.port).parse().unwrap();

        let mut enc_buf = vec![0u8; 2048];
        let mut dec_buf = vec![0u8; 2048];
        let mut rx_buf = vec![0u8; 2048];

        // Session 1: complete handshake and reflect one packet from client socket 1.
        {
            let mut client_tunn = Tunn::new(
                bundle.decode_client_private().unwrap(),
                bundle.decode_server_public().unwrap(),
                None,
                None,
                1,
                None,
            );
            let client_sock = UdpSocket::bind("127.0.0.1:0").await.unwrap();

            if let TunnResult::WriteToNetwork(init) =
                client_tunn.format_handshake_initiation(&mut enc_buf, false)
            {
                client_sock.send_to(init, server_addr).await.unwrap();
            } else {
                panic!("expected HandshakeInit in session 1");
            }

            let (n, _) =
                tokio::time::timeout(Duration::from_secs(2), client_sock.recv_from(&mut rx_buf))
                    .await
                    .expect("session 1 handshake response timed out")
                    .unwrap();
            if let TunnResult::WriteToNetwork(keepalive) =
                client_tunn.decapsulate(None, &rx_buf[..n], &mut dec_buf)
            {
                client_sock.send_to(keepalive, server_addr).await.unwrap();
            } else {
                panic!("expected keepalive in session 1");
            }

            let outbound = make_ipv4_tcp_syn([10, 7, 0, 2], [10, 7, 0, 1]);
            if let TunnResult::WriteToNetwork(wire) = client_tunn.encapsulate(&outbound, &mut enc_buf)
            {
                client_sock.send_to(wire, server_addr).await.unwrap();
            } else {
                panic!("expected WriteToNetwork in session 1");
            }

            let (n, _) =
                tokio::time::timeout(Duration::from_secs(2), client_sock.recv_from(&mut rx_buf))
                    .await
                    .expect("session 1 reflected packet timed out")
                    .unwrap();
            match client_tunn.decapsulate(None, &rx_buf[..n], &mut dec_buf) {
                TunnResult::WriteToTunnelV4(reflected, src_ip) => {
                    assert_eq!(src_ip, std::net::Ipv4Addr::new(10, 7, 0, 1));
                    assert_eq!(&reflected[20..40], &outbound[20..40]);
                }
                other => panic!("unexpected session 1 decapsulate result: {other:?}"),
            }
        }

        // Session 2: fresh Tunn + fresh ephemeral UDP port (simulating iOS recreating utun4).
        {
            let mut client_tunn = Tunn::new(
                bundle.decode_client_private().unwrap(),
                bundle.decode_server_public().unwrap(),
                None,
                None,
                2,
                None,
            );
            let client_sock = UdpSocket::bind("127.0.0.1:0").await.unwrap();

            if let TunnResult::WriteToNetwork(init) =
                client_tunn.format_handshake_initiation(&mut enc_buf, false)
            {
                client_sock.send_to(init, server_addr).await.unwrap();
            } else {
                panic!("expected HandshakeInit in session 2");
            }

            let (n, _) =
                tokio::time::timeout(Duration::from_secs(2), client_sock.recv_from(&mut rx_buf))
                    .await
                    .expect("session 2 handshake response timed out")
                    .unwrap();
            if let TunnResult::WriteToNetwork(keepalive) =
                client_tunn.decapsulate(None, &rx_buf[..n], &mut dec_buf)
            {
                client_sock.send_to(keepalive, server_addr).await.unwrap();
            } else {
                panic!("expected keepalive in session 2");
            }

            let outbound = make_ipv4_tcp_syn([10, 7, 0, 2], [10, 7, 0, 1]);
            if let TunnResult::WriteToNetwork(wire) = client_tunn.encapsulate(&outbound, &mut enc_buf)
            {
                client_sock.send_to(wire, server_addr).await.unwrap();
            } else {
                panic!("expected WriteToNetwork in session 2");
            }

            let (n, _) =
                tokio::time::timeout(Duration::from_secs(2), client_sock.recv_from(&mut rx_buf))
                    .await
                    .expect("session 2 reflected packet timed out")
                    .unwrap();
            match client_tunn.decapsulate(None, &rx_buf[..n], &mut dec_buf) {
                TunnResult::WriteToTunnelV4(reflected, src_ip) => {
                    assert_eq!(src_ip, std::net::Ipv4Addr::new(10, 7, 0, 1));
                    assert_eq!(&reflected[12..16], &[10, 7, 0, 1]);
                    assert_eq!(&reflected[16..20], &[10, 7, 0, 2]);
                    assert_eq!(&reflected[20..40], &outbound[20..40]);
                }
                other => panic!("unexpected session 2 decapsulate result: {other:?}"),
            }
        }

        reflector.stop().await;
    }

    #[tokio::test]
    async fn boringtun_reflector_recovers_after_stale_session_error() {
        let bundle = WgKeyBundle::generate();
        let reflector = WgReflectorHandle::start_for(bundle.clone(), 0, "198.18.0.1")
            .await
            .expect("reflector failed to bind");
        let server_addr: SocketAddr = format!("127.0.0.1:{}", reflector.port).parse().unwrap();

        let mut enc_buf = vec![0u8; 2048];
        let mut dec_buf = vec![0u8; 2048];
        let mut rx_buf = vec![0u8; 2048];

        // Simulate stale encrypted WireGuard transport datagrams arriving after suspension.
        let stale_sock = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let mut stale_transport = vec![0u8; 48];
        stale_transport[0] = 4; // WireGuard Type 4 (Transport Data)
        stale_transport[4..8].copy_from_slice(&0xDEADBEEFu32.to_le_bytes());
        stale_sock.send_to(&stale_transport, server_addr).await.unwrap();
        tokio::time::sleep(Duration::from_millis(20)).await;
        stale_sock.send_to(&stale_transport, server_addr).await.unwrap();
        tokio::time::sleep(Duration::from_millis(40)).await;

        // Fresh client session should recover cleanly and reflect 198.18.0.2 <-> 198.18.0.1 traffic.
        let mut client_tunn = Tunn::new(
            bundle.decode_client_private().unwrap(),
            bundle.decode_server_public().unwrap(),
            None,
            None,
            1,
            None,
        );
        let client_sock = UdpSocket::bind("127.0.0.1:0").await.unwrap();

        if let TunnResult::WriteToNetwork(init) =
            client_tunn.format_handshake_initiation(&mut enc_buf, false)
        {
            client_sock.send_to(init, server_addr).await.unwrap();
        } else {
            panic!("expected HandshakeInit after stale session");
        }

        let (n, _) =
            tokio::time::timeout(Duration::from_secs(2), client_sock.recv_from(&mut rx_buf))
                .await
                .expect("handshake response timed out after stale errors")
                .unwrap();
        if let TunnResult::WriteToNetwork(keepalive) =
            client_tunn.decapsulate(None, &rx_buf[..n], &mut dec_buf)
        {
            client_sock.send_to(keepalive, server_addr).await.unwrap();
        } else {
            panic!("expected keepalive after HandshakeResponse");
        }

        let outbound = make_ipv4_tcp_syn([198, 18, 0, 2], [198, 18, 0, 1]);
        if let TunnResult::WriteToNetwork(wire) = client_tunn.encapsulate(&outbound, &mut enc_buf) {
            client_sock.send_to(wire, server_addr).await.unwrap();
        } else {
            panic!("expected WriteToNetwork");
        }

        let (n, _) =
            tokio::time::timeout(Duration::from_secs(2), client_sock.recv_from(&mut rx_buf))
                .await
                .expect("reflected packet timed out after stale session recovery")
                .unwrap();
        match client_tunn.decapsulate(None, &rx_buf[..n], &mut dec_buf) {
            TunnResult::WriteToTunnelV4(reflected, src_ip) => {
                assert_eq!(src_ip, std::net::Ipv4Addr::new(198, 18, 0, 1));
                assert_eq!(&reflected[12..16], &[198, 18, 0, 1]);
                assert_eq!(&reflected[16..20], &[198, 18, 0, 2]);
                assert_eq!(&reflected[20..40], &outbound[20..40]);
            }
            other => panic!("unexpected decapsulate result after recovery: {other:?}"),
        }

        reflector.stop().await;
    }
}
