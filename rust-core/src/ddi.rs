use std::path::{Path, PathBuf};
use std::sync::OnceLock;
use std::time::Duration;

use idevice::provider::{IdeviceProvider, TcpProvider};
use idevice::rsd::RsdHandshake;
use idevice::services::lockdown::LockdownClient;
use idevice::services::mobile_image_mounter::ImageMounter;
use idevice::tcp::handle::AdapterHandle;
use idevice::{Idevice, IdeviceService};
use sha2::{Digest, Sha256, Sha384};
use tokio::io::AsyncWriteExt as _;
use tokio::sync::Mutex as AsyncMutex;

use crate::logger::log_info;

const DDI_BASE_URL: &str =
    "https://github.com/doronz88/DeveloperDiskImage/raw/main/PersonalizedImages/Xcode_iOS_DDI_Personalized";
const RSD_IMAGE_MOUNTER_SERVICE: &str = "com.apple.mobile.mobile_image_mounter.shim.remote";
const HTTP_CONNECT_TIMEOUT: Duration = Duration::from_secs(15);
/// Abort a download that stalls (no bytes received) for this long instead of hanging forever.
const HTTP_READ_TIMEOUT: Duration = Duration::from_secs(30);

struct DdiArtifact {
    filename: &'static str,
    min_bytes: u64,
    /// Hard cap so a misbehaving server can't fill the phone's storage.
    max_bytes: u64,
}

const DDI_ARTIFACTS: &[DdiArtifact] = &[
    DdiArtifact {
        filename: "Image.dmg",
        min_bytes: 1_000_000,
        max_bytes: 512 * 1024 * 1024,
    },
    DdiArtifact {
        filename: "Image.dmg.trustcache",
        min_bytes: 64,
        max_bytes: 16 * 1024 * 1024,
    },
    DdiArtifact {
        filename: "BuildManifest.plist",
        min_bytes: 1_024,
        max_bytes: 64 * 1024 * 1024,
    },
];

/// Serializes downloads so the Settings "Download" button and an on-demand mount can't
/// write the same temp files concurrently.
fn download_lock() -> &'static AsyncMutex<()> {
    static LOCK: OnceLock<AsyncMutex<()>> = OnceLock::new();
    LOCK.get_or_init(|| AsyncMutex::new(()))
}

pub fn ddi_dir(data_dir: &Path) -> PathBuf {
    data_dir.join("ddi")
}

/// Cheap presence check (file sizes only) — called from the status poll, so no hashing here.
pub fn has_cached_ddi(data_dir: &Path) -> bool {
    let dir = ddi_dir(data_dir);
    DDI_ARTIFACTS.iter().all(|art| {
        std::fs::metadata(dir.join(art.filename))
            .map(|m| m.len() >= art.min_bytes)
            .unwrap_or(false)
    })
}

/// Checks that `image` and `trust_cache` match the digests that `build_manifest` (which is
/// what gets sent to Apple TSS for signing) declares for them. Catches truncated/corrupted
/// downloads and mixed sets (e.g. files fetched before and after an upstream DDI update)
/// before a slow TSS round-trip + upload that would fail on the device anyway.
pub fn verify_ddi_set(image: &[u8], trust_cache: &[u8], build_manifest: &[u8]) -> Result<(), String> {
    let manifest: plist::Value = plist::from_bytes(build_manifest)
        .map_err(|e| format!("BuildManifest.plist is not a valid plist: {e}"))?;
    let identities = manifest
        .as_dictionary()
        .and_then(|d| d.get("BuildIdentities"))
        .and_then(|v| v.as_array())
        .ok_or_else(|| "BuildManifest.plist has no BuildIdentities".to_string())?;

    let img_384 = Sha384::digest(image);
    let tc_384 = Sha384::digest(trust_cache);
    let img_256 = Sha256::digest(image);
    let tc_256 = Sha256::digest(trust_cache);
    let matches = |expected: Option<&[u8]>, d384: &[u8], d256: &[u8]| match expected {
        Some(e) if e.len() == 48 => e == d384,
        Some(e) if e.len() == 32 => e == d256,
        _ => false,
    };

    let ok = identities.iter().any(|identity| {
        let entry_digest = |key: &str| {
            identity
                .as_dictionary()
                .and_then(|d| d.get("Manifest"))
                .and_then(|m| m.as_dictionary())
                .and_then(|m| m.get(key))
                .and_then(|e| e.as_dictionary())
                .and_then(|e| e.get("Digest"))
                .and_then(|d| d.as_data())
        };
        matches(entry_digest("PersonalizedDMG"), &img_384, &img_256)
            && matches(entry_digest("LoadableTrustCache"), &tc_384, &tc_256)
    });

    if ok {
        Ok(())
    } else {
        Err("Developer Disk Image failed integrity check (Image.dmg / trustcache do not match BuildManifest.plist)".to_string())
    }
}

async fn purge_ddi_cache(data_dir: &Path) {
    let dir = ddi_dir(data_dir);
    for art in DDI_ARTIFACTS {
        let _ = tokio::fs::remove_file(dir.join(art.filename)).await;
        let _ = tokio::fs::remove_file(dir.join(format!("{}.tmp", art.filename))).await;
    }
}

async fn verify_cached_files(data_dir: &Path) -> Result<(Vec<u8>, Vec<u8>, Vec<u8>), String> {
    let (image, trust_cache, build_manifest) = read_cached_ddi(data_dir).await?;
    // Hashing ~20 MB is CPU-bound; keep it off the async worker threads.
    tokio::task::spawn_blocking(move || {
        verify_ddi_set(&image, &trust_cache, &build_manifest)?;
        Ok((image, trust_cache, build_manifest))
    })
    .await
    .map_err(|e| format!("DDI verification task failed: {e}"))?
}

async fn download_artifact(
    client: &reqwest::Client,
    art: &DdiArtifact,
    dest: &Path,
) -> Result<u64, String> {
    let url = format!("{DDI_BASE_URL}/{}", art.filename);
    log_info(format!("Downloading {}...", art.filename));

    let mut resp = client
        .get(&url)
        .send()
        .await
        .map_err(|e| format!("failed to download {}: {e}", art.filename))?;
    if !resp.status().is_success() {
        return Err(format!(
            "download failed for {} (HTTP {})",
            art.filename,
            resp.status()
        ));
    }
    if resp.content_length().is_some_and(|len| len > art.max_bytes) {
        return Err(format!("{} is larger than expected", art.filename));
    }

    // Stream straight to disk: avoids holding the whole image in RAM on the phone.
    let tmp = dest.with_file_name(format!("{}.tmp", art.filename));
    let result: Result<u64, String> = async {
        let mut file = tokio::fs::File::create(&tmp)
            .await
            .map_err(|e| format!("failed writing {}: {e}", art.filename))?;
        let mut written: u64 = 0;
        while let Some(chunk) = resp
            .chunk()
            .await
            .map_err(|e| format!("failed reading {} body: {e}", art.filename))?
        {
            written += chunk.len() as u64;
            if written > art.max_bytes {
                return Err(format!("{} is larger than expected", art.filename));
            }
            file.write_all(&chunk)
                .await
                .map_err(|e| format!("failed writing {}: {e}", art.filename))?;
        }
        if written < art.min_bytes {
            return Err(format!(
                "downloaded {} is unexpectedly small ({written} bytes)",
                art.filename
            ));
        }
        file.sync_all()
            .await
            .map_err(|e| format!("failed writing {}: {e}", art.filename))?;
        Ok(written)
    }
    .await;

    match result {
        Ok(written) => {
            tokio::fs::rename(&tmp, dest)
                .await
                .map_err(|e| format!("failed saving {}: {e}", art.filename))?;
            Ok(written)
        }
        Err(e) => {
            let _ = tokio::fs::remove_file(&tmp).await;
            Err(e)
        }
    }
}

pub async fn download_ddi_if_needed(data_dir: PathBuf) -> Result<(), String> {
    let _guard = download_lock().lock().await;
    if has_cached_ddi(&data_dir) {
        return Ok(());
    }

    let dir = ddi_dir(&data_dir);
    tokio::fs::create_dir_all(&dir)
        .await
        .map_err(|e| format!("failed to create DDI cache dir: {e}"))?;

    let client = reqwest::Client::builder()
        .user_agent("PinLock/1.0")
        .https_only(true)
        .connect_timeout(HTTP_CONNECT_TIMEOUT)
        .read_timeout(HTTP_READ_TIMEOUT)
        .build()
        .map_err(|e| format!("failed to initialize HTTP client: {e}"))?;

    for art in DDI_ARTIFACTS {
        let dest = dir.join(art.filename);
        let already_ok = tokio::fs::metadata(&dest)
            .await
            .map(|m| m.len() >= art.min_bytes)
            .unwrap_or(false);
        if already_ok {
            continue;
        }
        let written = download_artifact(&client, art, &dest).await?;
        log_info(format!(
            "Cached {} ({:.1} MB)",
            art.filename,
            written as f64 / (1024.0 * 1024.0)
        ));
    }

    if let Err(e) = verify_cached_files(&data_dir).await {
        purge_ddi_cache(&data_dir).await;
        return Err(e);
    }
    log_info("Developer Disk Image verified against BuildManifest digests");
    Ok(())
}

/// Returns the cached DDI after verifying it, re-downloading once if the cache is corrupt.
async fn load_verified_ddi(data_dir: &Path) -> Result<(Vec<u8>, Vec<u8>, Vec<u8>), String> {
    download_ddi_if_needed(data_dir.to_path_buf()).await?;
    match verify_cached_files(data_dir).await {
        Ok(set) => Ok(set),
        Err(e) => {
            log_info(format!("{e}; purging cache and re-downloading"));
            purge_ddi_cache(data_dir).await;
            download_ddi_if_needed(data_dir.to_path_buf()).await?;
            verify_cached_files(data_dir).await
        }
    }
}

pub async fn query_device_info(provider: TcpProvider) -> Result<u64, String> {
    let mut lockdown = LockdownClient::connect(&provider)
        .await
        .map_err(|e| format!("Lockdown TCP connect failed: {e:?}"))?;

    if let Ok(ver) = lockdown.get_value(Some("ProductVersion"), None).await {
        if let Some(s) = ver.as_string() {
            log_info(format!("Lockdown pre-session iOS version: {s}"));
        }
    }

    let pairing = provider
        .get_pairing_file()
        .await
        .map_err(|e| format!("failed reading pairing file: {e:?}"))?;

    lockdown
        .start_session(&pairing)
        .await
        .map_err(|e| format!("Lockdown TLS start_session failed: {e:?}"))?;
    log_info("Lockdown TLS session established");

    let ecid_val = lockdown
        .get_value(Some("UniqueChipID"), None)
        .await
        .map_err(|e| format!("failed reading UniqueChipID: {e:?}"))?;

    ecid_val
        .as_unsigned_integer()
        .ok_or_else(|| "UniqueChipID is not an unsigned integer".to_string())
}

pub async fn query_ecid_rsd(
    handle: &mut AdapterHandle,
    handshake: &RsdHandshake,
) -> Result<u64, String> {
    if let Some(val) = handshake
        .properties
        .get("UniqueChipID")
        .or_else(|| handshake.properties.get("ECID"))
        .and_then(|v| v.as_unsigned_integer())
    {
        return Ok(val);
    }

    let port = handshake
        .services
        .get("com.apple.mobile.lockdown.remote.trusted")
        .map(|s| s.port)
        .ok_or_else(|| "Trusted remote lockdown service not found in RSD".to_string())?;

    let stream = handle
        .connect(port)
        .await
        .map_err(|e| format!("RSD lockdown connect failed: {e:?}"))?;
    let mut idevice = Idevice::new(Box::new(stream), "PinLock");
    idevice
        .rsd_checkin()
        .await
        .map_err(|e| format!("RSD lockdown checkin failed: {e:?}"))?;
    let mut lockdown = LockdownClient::new(idevice);

    let ecid_val = lockdown
        .get_value(Some("UniqueChipID"), None)
        .await
        .map_err(|e| format!("RSD UniqueChipID lookup failed: {e:?}"))?;

    ecid_val
        .as_unsigned_integer()
        .ok_or_else(|| "UniqueChipID is not an unsigned integer".to_string())
}

pub async fn ensure_personalized_ddi_mounted_rsd(
    handle: &mut AdapterHandle,
    handshake: &mut RsdHandshake,
    ecid: u64,
    data_dir: PathBuf,
) -> Result<(), String> {
    let port = handshake
        .services
        .get(RSD_IMAGE_MOUNTER_SERVICE)
        .map(|s| s.port)
        .ok_or_else(|| format!("{RSD_IMAGE_MOUNTER_SERVICE} not found in RSD services"))?;

    let stream = handle
        .connect(port)
        .await
        .map_err(|e| format!("RSD ImageMounter TCP connect failed: {e:?}"))?;
    let mut idevice = Idevice::new(Box::new(stream), "PinLock");
    idevice
        .rsd_checkin()
        .await
        .map_err(|e| format!("RSD ImageMounter checkin failed: {e:?}"))?;
    let mut mounter = ImageMounter::new(idevice);

    if mounter.lookup_image("Personalized").await.is_ok() {
        log_info("Personalized DDI already mounted (via RSD)");
        return Ok(());
    }

    log_info("Personalized DDI not mounted; preparing DDI files...");
    let (image, trust_cache, build_manifest) = load_verified_ddi(&data_dir).await?;

    log_info("Mounting Personalized DDI via RSD + Apple TSS...");
    mounter
        .mount_personalized_rsd(handle, handshake, image, trust_cache, &build_manifest, None, ecid)
        .await
        .map_err(|e| format!("RSD mount_personalized failed: {e:?}"))?;

    log_info("Personalized DDI mounted successfully (via RSD)");
    Ok(())
}

pub async fn ensure_personalized_ddi_mounted(
    provider: TcpProvider,
    ecid: u64,
    data_dir: PathBuf,
) -> Result<(), String> {
    {
        let mut mounter = ImageMounter::connect(&provider)
            .await
            .map_err(|e| format!("Lockdown mobile_image_mounter connect failed: {e:?}"))?;
        if mounter.lookup_image("Personalized").await.is_ok() {
            log_info("Personalized Developer Disk Image already mounted (via Lockdown)");
            return Ok(());
        }
    }

    log_info("Personalized DDI not mounted (Lockdown); preparing DDI files...");
    let (image, trust_cache, build_manifest) = load_verified_ddi(&data_dir).await?;

    log_info("Mounting Personalized DDI via Lockdown + Apple TSS...");
    let mut mounter = ImageMounter::connect(&provider)
        .await
        .map_err(|e| format!("failed reconnecting mobile_image_mounter: {e:?}"))?;

    mounter
        .mount_personalized(&provider, image, trust_cache, &build_manifest, None, ecid)
        .await
        .map_err(|e| format!("Lockdown mount_personalized failed: {e:?}"))?;

    log_info("Personalized DDI mounted successfully (via Lockdown)");
    Ok(())
}

async fn read_cached_ddi(data_dir: &Path) -> Result<(Vec<u8>, Vec<u8>, Vec<u8>), String> {
    let dir = ddi_dir(data_dir);
    let image = tokio::fs::read(dir.join("Image.dmg"))
        .await
        .map_err(|e| format!("failed reading Image.dmg: {e}"))?;
    let trust_cache = tokio::fs::read(dir.join("Image.dmg.trustcache"))
        .await
        .map_err(|e| format!("failed reading Image.dmg.trustcache: {e}"))?;
    let build_manifest = tokio::fs::read(dir.join("BuildManifest.plist"))
        .await
        .map_err(|e| format!("failed reading BuildManifest.plist: {e}"))?;
    Ok((image, trust_cache, build_manifest))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn manifest_with(img_digest: &[u8], tc_digest: &[u8]) -> Vec<u8> {
        let entry = |d: &[u8]| {
            let mut e = plist::Dictionary::new();
            e.insert("Digest".into(), plist::Value::Data(d.to_vec()));
            plist::Value::Dictionary(e)
        };
        let mut manifest = plist::Dictionary::new();
        manifest.insert("PersonalizedDMG".into(), entry(img_digest));
        manifest.insert("LoadableTrustCache".into(), entry(tc_digest));
        let mut identity = plist::Dictionary::new();
        identity.insert("Manifest".into(), plist::Value::Dictionary(manifest));
        let mut root = plist::Dictionary::new();
        root.insert(
            "BuildIdentities".into(),
            plist::Value::Array(vec![plist::Value::Dictionary(identity)]),
        );
        let mut out = Vec::new();
        plist::to_writer_xml(&mut out, &plist::Value::Dictionary(root)).unwrap();
        out
    }

    #[test]
    fn verify_ddi_set_accepts_matching_sha384_and_sha256_digests() {
        let image = vec![7u8; 4096];
        let tc = vec![9u8; 128];
        let m384 = manifest_with(&Sha384::digest(&image), &Sha384::digest(&tc));
        assert!(verify_ddi_set(&image, &tc, &m384).is_ok());
        let m256 = manifest_with(&Sha256::digest(&image), &Sha256::digest(&tc));
        assert!(verify_ddi_set(&image, &tc, &m256).is_ok());
    }

    #[test]
    fn verify_ddi_set_rejects_tampered_truncated_or_mixed_files() {
        let image = vec![7u8; 4096];
        let tc = vec![9u8; 128];
        let manifest = manifest_with(&Sha384::digest(&image), &Sha384::digest(&tc));

        let mut tampered = image.clone();
        tampered[100] ^= 0xFF;
        assert!(verify_ddi_set(&tampered, &tc, &manifest).is_err());
        assert!(verify_ddi_set(&image[..2048], &tc, &manifest).is_err());
        assert!(verify_ddi_set(&image, &[0u8; 128], &manifest).is_err());
        assert!(verify_ddi_set(&image, &tc, b"not a plist").is_err());
    }

    /// Run with `PINLOCK_DDI_DIR=/path/to/ddi cargo test -- --ignored` against a real download.
    #[test]
    #[ignore]
    fn verify_real_ddi_from_env() {
        let Some(dir) = std::env::var_os("PINLOCK_DDI_DIR").map(PathBuf::from) else {
            return;
        };
        let read = |name: &str| std::fs::read(dir.join(name)).expect(name);
        let image = read("Image.dmg");
        let tc = read("Image.dmg.trustcache");
        let manifest = read("BuildManifest.plist");
        verify_ddi_set(&image, &tc, &manifest).expect("real DDI set should verify");
        let mut bad = image.clone();
        let mid = bad.len() / 2;
        bad[mid] ^= 1;
        assert!(verify_ddi_set(&bad, &tc, &manifest).is_err());
    }

    #[test]
    fn has_cached_ddi_requires_all_files_at_minimum_size() {
        let dir = std::env::temp_dir().join(format!("pinlock-ddi-test-{}", std::process::id()));
        let ddi = ddi_dir(&dir);
        std::fs::create_dir_all(&ddi).unwrap();
        assert!(!has_cached_ddi(&dir));
        for art in DDI_ARTIFACTS {
            std::fs::write(ddi.join(art.filename), vec![0u8; art.min_bytes as usize]).unwrap();
        }
        assert!(has_cached_ddi(&dir));
        std::fs::write(ddi.join("Image.dmg"), b"short").unwrap();
        assert!(!has_cached_ddi(&dir));
        let _ = std::fs::remove_dir_all(&dir);
    }
}
