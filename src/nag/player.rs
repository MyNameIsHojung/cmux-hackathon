use anyhow::{Context, Result};
use rodio::{Decoder, OutputStream, Sink};
use std::fs::File;
use std::io::BufReader;
use std::path::Path;

pub fn play_blocking(path: &Path) -> Result<()> {
    play_blocking_with_volume(path, 1.0)
}

pub fn play_blocking_with_volume(path: &Path, volume: f32) -> Result<()> {
    let (_stream, handle) = OutputStream::try_default().context("no audio output device")?;
    let sink = Sink::try_new(&handle)?;
    sink.set_volume(volume.clamp(0.0, 1.5));
    let file = BufReader::new(File::open(path)?);
    let source = Decoder::new(file)?;
    sink.append(source);
    sink.sleep_until_end();
    Ok(())
}
