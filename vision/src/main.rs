use std::fs;
use std::io::Read;
use std::path::Path;
use std::process;
use std::time::Duration;

use ocrs::TextItem;
use rten::Model;
use serde::Serialize;
use sha2::{Digest, Sha256};

#[derive(Serialize)]
struct OcrOutput {
    text: String,
    lines: Vec<TextLine>,
    screen_width: u32,
    screen_height: u32,
}

#[derive(Serialize)]
struct TextLine {
    text: String,
    x: f32,
    y: f32,
    width: f32,
    height: f32,
    words: Vec<Word>,
}

#[derive(Serialize)]
struct Word {
    text: String,
    x: f32,
    y: f32,
    width: f32,
    height: f32,
    cx: f32,
    cy: f32,
}

fn main() {
    let args: Vec<String> = std::env::args().collect();

    if args.len() < 2 {
        eprintln!("Usage: vision_ocr <png_file>");
        process::exit(1);
    }

    let png_path = &args[1];
    let png_data = match std::fs::read(png_path) {
        Ok(d) => d,
        Err(e) => {
            eprintln!("Failed to read {}: {}", png_path, e);
            process::exit(1);
        }
    };

    let img = match image::load_from_memory(&png_data) {
        Ok(i) => i.into_rgb8(),
        Err(e) => {
            eprintln!("Failed to decode PNG: {}", e);
            process::exit(1);
        }
    };

    let width = img.width();
    let height = img.height();

    let engine = match init_engine() {
        Ok(e) => e,
        Err(e) => {
            eprintln!("Engine init failed: {}", e);
            process::exit(1);
        }
    };

    let src = match ocrs::ImageSource::from_bytes(img.as_raw(), img.dimensions()) {
        Ok(s) => s,
        Err(e) => {
            eprintln!("Failed to create image source: {}", e);
            process::exit(1);
        }
    };

    let prepared = match engine.prepare_input(src) {
        Ok(p) => p,
        Err(e) => {
            eprintln!("OCR prepare failed: {}", e);
            process::exit(1);
        }
    };

    let raw_words = match engine.detect_words(&prepared) {
        Ok(w) => w,
        Err(e) => {
            eprintln!("OCR word detection failed: {}", e);
            process::exit(1);
        }
    };

    let text_lines = engine.find_text_lines(&prepared, &raw_words);

    let recognized = match engine.recognize_text(&prepared, &text_lines) {
        Ok(r) => r,
        Err(e) => {
            eprintln!("OCR text recognition failed: {}", e);
            process::exit(1);
        }
    };

    let mut lines = Vec::new();
    let mut full_text = String::new();

    for line_opt in &recognized {
        let line = match line_opt {
            Some(l) => l,
            None => continue,
        };

        let line_text = line.to_string();
        let line_text = line_text.trim();
        if line_text.is_empty() {
            continue;
        }

        let line_rect = line.bounding_rect();

        let mut words_out = Vec::new();
        for w in line.words() {
            let word_text = w.to_string();
            let word_text = word_text.trim();
            if word_text.is_empty() {
                continue;
            }
            let r = w.bounding_rect();
            let cx = r.top_left().x as f32 + r.width() as f32 / 2.0;
            let cy = r.top_left().y as f32 + r.height() as f32 / 2.0;
            words_out.push(Word {
                text: word_text.to_string(),
                x: r.top_left().x as f32,
                y: r.top_left().y as f32,
                width: r.width() as f32,
                height: r.height() as f32,
                cx,
                cy,
            });
        }

        if !full_text.is_empty() {
            full_text.push('\n');
        }
        full_text.push_str(line_text);

        lines.push(TextLine {
            text: line_text.to_string(),
            x: line_rect.top_left().x as f32,
            y: line_rect.top_left().y as f32,
            width: line_rect.width() as f32,
            height: line_rect.height() as f32,
            words: words_out,
        });
    }

    let output = OcrOutput {
        text: full_text,
        lines,
        screen_width: width,
        screen_height: height,
    };

    println!(
        "{}",
        serde_json::to_string(&output).expect("Failed to serialise OCR output to JSON")
    );
}

fn init_engine() -> Result<ocrs::OcrEngine, String> {
    let cache_dir = dirs_next::cache_dir()
        .ok_or_else(|| "Could not determine system cache directory".to_string())?
        .join("fdtools-mcp")
        .join("models");

    std::fs::create_dir_all(&cache_dir)
        .map_err(|e| format!("Failed to create model cache dir '{}': {}", cache_dir.display(), e))?;

    let detection_path = cache_dir.join("text-detection.rten");
    let recognition_path = cache_dir.join("text-recognition.rten");

    if !detection_path.exists() {
        eprintln!("Downloading text detection model (~8MB)...");
        let _guard = acquire_download_lock(&cache_dir)?;
        // Double-check after acquiring lock — another process may have
        // completed the download while we were waiting.
        if !detection_path.exists() {
            let tmp = cache_dir.join("text-detection.rten.tmp");
            download_model(
                "https://ocrs-models.s3-accelerate.amazonaws.com/text-detection.rten",
                &tmp,
            )?;
            fs::rename(&tmp, &detection_path)
                .map_err(|e| format!("Failed to finalize detection model: {}", e))?;
        }
    }
    if !recognition_path.exists() {
        eprintln!("Downloading text recognition model (~12MB)...");
        let _guard = acquire_download_lock(&cache_dir)?;
        if !recognition_path.exists() {
            let tmp = cache_dir.join("text-recognition.rten.tmp");
            download_model(
                "https://ocrs-models.s3-accelerate.amazonaws.com/text-recognition.rten",
                &tmp,
            )?;
            fs::rename(&tmp, &recognition_path)
                .map_err(|e| format!("Failed to finalize recognition model: {}", e))?;
        }
    }

    let detection_bytes = {
        verify_model_hash(&detection_path)?;
        std::fs::read(&detection_path)
            .map_err(|e| format!("Failed to read detection model '{}': {}", detection_path.display(), e))?
    };
    let recognition_bytes = {
        verify_model_hash(&recognition_path)?;
        std::fs::read(&recognition_path)
            .map_err(|e| format!("Failed to read recognition model '{}': {}", recognition_path.display(), e))?
    };

    let detection_model = Model::load(detection_bytes)
        .map_err(|e| format!("Failed to load detection model: {}", e))?;
    let recognition_model = Model::load(recognition_bytes)
        .map_err(|e| format!("Failed to load recognition model: {}", e))?;

    let engine = ocrs::OcrEngine::new(ocrs::OcrEngineParams {
        detection_model: Some(detection_model),
        recognition_model: Some(recognition_model),
        ..Default::default()
    })
    .map_err(|e| format!("Failed to initialise OCR engine: {}", e))?;

    Ok(engine)
}

fn download_model(url: &str, path: &Path) -> Result<(), String> {
    let response = ureq::get(url)
        .call()
        .map_err(|e| format!("Failed to download model from {}: {}", url, e))?;
    let mut data = Vec::new();
    response
        .into_body()
        .into_reader()
        .read_to_end(&mut data)
        .map_err(|e| format!("Failed to read downloaded model data: {}", e))?;

    // Verify SHA-256 hash and write sidecar for subsequent integrity checks
    let hash = Sha256::digest(&data);
    let hash_hex = format!("{:x}", hash);
    let sidecar_path = path.with_extension("rten.sha256");
    std::fs::write(&sidecar_path, &hash_hex)
        .map_err(|e| format!("Failed to write hash sidecar to '{}': {}", sidecar_path.display(), e))?;

    std::fs::write(path, &data)
        .map_err(|e| format!("Failed to write model to '{}': {}", path.display(), e))?;
    eprintln!("  Downloaded {} bytes, SHA-256: {}", data.len(), hash_hex);
    Ok(())
}

/// Verify a model file against its SHA-256 sidecar if one exists.
/// Prints a warning if the sidecar is missing but does not fail,
/// so existing installations without sidecars continue to work.
fn verify_model_hash(path: &Path) -> Result<(), String> {
    let sidecar_path = path.with_extension("rten.sha256");
    let expected = match std::fs::read_to_string(&sidecar_path) {
        Ok(h) => h.trim().to_string(),
        Err(_) => {
            eprintln!("  No hash sidecar found for '{}' — skipping verification", path.display());
            return Ok(());
        }
    };

    let data = std::fs::read(path)
        .map_err(|e| format!("Failed to read model for hash verification: {}", e))?;
    let actual = format!("{:x}", Sha256::digest(&data));

    if actual != expected {
        return Err(format!(
            "SHA-256 mismatch for '{}': expected {}, got {}. Delete the file and re-download.",
            path.display(), expected, actual
        ));
    }
    Ok(())
}

/// Acquire a file-based lock to prevent concurrent model downloads
/// across multiple OCR processes. Returns a guard whose Drop releases
/// the lock. Detects stale locks by checking the file's age.
fn acquire_download_lock(cache_dir: &Path) -> Result<LockGuard, String> {
    let lock_path = cache_dir.join(".download.lock");
    let max_attempts = 120; // 60s total with 500ms sleep

    for attempt in 0..max_attempts {
        // Check if lock is stale — older than 5 minutes (300s) means
        // the holding process likely crashed.
        if lock_path.exists() {
            if let Ok(metadata) = fs::metadata(&lock_path) {
                if let Ok(modified) = metadata.modified() {
                    if let Ok(elapsed) = modified.elapsed() {
                        if elapsed > Duration::from_secs(300) {
                            eprintln!("Removing stale lock (age: {:?})", elapsed);
                            let _ = fs::remove_file(&lock_path);
                        }
                    }
                }
            }
        }

        match fs::OpenOptions::new()
            .create_new(true)
            .write(true)
            .open(&lock_path)
        {
            Ok(f) => {
                return Ok(LockGuard { _file: f, path: lock_path });
            }
            Err(_) => {
                if attempt >= 60 {
                    return Err(format!(
                        "Timed out waiting for download lock (60s). If no other process is downloading, remove '{}' manually.",
                        lock_path.display()
                    ));
                }
                std::thread::sleep(Duration::from_millis(500));
            }
        }
    }
    Err(format!(
        "Failed to acquire download lock after {} attempts. Remove '{}' manually if no other process is downloading.",
        max_attempts,
        lock_path.display()
    ))
}

struct LockGuard {
    _file: fs::File,
    path: std::path::PathBuf,
}

impl Drop for LockGuard {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.path);
    }
}
