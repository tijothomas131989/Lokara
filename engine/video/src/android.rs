//! H.264 through Android's MediaCodec, and MP4 through its MediaMuxer.
//! H.264 plays everywhere; other formats can join later behind the same port.

use crate::colour::{Layout, to_video};
use crate::ffi::*;
use core::ffi::{CStr, c_int};
use core::ptr::{NonNull, null_mut};
use lokara_application::ports::{
    CodecError, EncodedPiece, FilmFile, Packet, Picture, PieceEncoder, VideoCodec,
};
use lokara_domain::film::VideoFormat;
use lokara_domain::frame_rate::FrameRate;
use std::fs::{self, File};
use std::os::fd::AsRawFd;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

const MIME: &CStr = c"video/avc";
/// Raise this when the settings below change, so that old pieces are not
/// joined with new ones.
const SETTINGS_VERSION: u32 = 1;
const SETUP_NAMES: [&CStr; 3] = [c"csd-0", c"csd-1", c"csd-2"];

// From android.media.MediaCodecInfo.CodecCapabilities.
const COLOUR_PLANAR: i32 = 19;
const COLOUR_FLEXIBLE: i32 = 0x7f42_0888;
const COLOUR_MIXED: i32 = 21;
// From android.media.MediaFormat.
const STANDARD_BT709: i32 = 1;
const RANGE_VIDEO: i32 = 2;
const TRANSFER_VIDEO: i32 = 3;

const WAIT_US: i64 = 10_000;
/// A working encoder answers far sooner, even in software.
const PATIENCE: Duration = Duration::from_secs(20);

fn failed(what: &str) -> CodecError {
    CodecError(what.into())
}

fn check(status: c_int, what: &str) -> Result<(), CodecError> {
    if status == OK { Ok(()) } else { Err(CodecError(format!("{what} (code {status}).",))) }
}

struct Format(NonNull<AMediaFormat>);

impl Format {
    fn new() -> Result<Self, CodecError> {
        // SAFETY: no arguments; null is handled.
        Self::own(unsafe { AMediaFormat_new() })
    }

    /// Takes over a format that Android says we must delete.
    fn own(format: *mut AMediaFormat) -> Result<Self, CodecError> {
        NonNull::new(format).map(Self).ok_or_else(|| failed("There is not enough memory."))
    }

    fn whole(&mut self, name: &CStr, value: i32) {
        // SAFETY: the format is ours and the name ends with a zero.
        unsafe { AMediaFormat_setInt32(self.0.as_ptr(), name.as_ptr(), value) };
    }

    fn get(&self, name: &CStr) -> Option<i32> {
        let mut value = 0;
        // SAFETY: as above; the value is written only when it exists.
        unsafe { AMediaFormat_getInt32(self.0.as_ptr(), name.as_ptr(), &mut value) }
            .then_some(value)
    }

    fn block(&self, name: &CStr) -> Option<Vec<u8>> {
        let (mut data, mut size) = (null_mut(), 0);
        // SAFETY: the format owns the memory until it changes; copied at once.
        unsafe {
            (AMediaFormat_getBuffer(self.0.as_ptr(), name.as_ptr(), &mut data, &mut size)
                && !data.is_null())
            .then(|| core::slice::from_raw_parts(data.cast::<u8>(), size).to_vec())
        }
    }

    /// What encoder and film file must both know.
    fn describe(&mut self, f: &VideoFormat) {
        // SAFETY: both strings end with a zero; Android copies them.
        unsafe { AMediaFormat_setString(self.0.as_ptr(), c"mime".as_ptr(), MIME.as_ptr()) };
        self.whole(c"width", f.width as i32);
        self.whole(c"height", f.height as i32);
        self.whole(c"color-standard", STANDARD_BT709);
        self.whole(c"color-range", RANGE_VIDEO);
        self.whole(c"color-transfer", TRANSFER_VIDEO);
        // SAFETY: as for whole().
        unsafe {
            let rate = f.rate.frames_per_second() as f32;
            AMediaFormat_setFloat(self.0.as_ptr(), c"frame-rate".as_ptr(), rate);
        }
    }
}

impl Drop for Format {
    fn drop(&mut self) {
        // SAFETY: ours, deleted once.
        unsafe { AMediaFormat_delete(self.0.as_ptr()) };
    }
}

struct Codec(NonNull<AMediaCodec>);

impl Codec {
    fn new() -> Result<Self, CodecError> {
        // SAFETY: the name ends with a zero; null is handled.
        NonNull::new(unsafe { AMediaCodec_createEncoderByType(MIME.as_ptr()) })
            .map(Self)
            .ok_or_else(|| failed("This phone has no free video encoder."))
    }

    fn name(&self) -> Option<String> {
        let mut name = null_mut();
        // SAFETY: on success the name is a C string that we must give back.
        unsafe {
            if AMediaCodec_getName(self.0.as_ptr(), &mut name) != OK || name.is_null() {
                return None;
            }
            let text = CStr::from_ptr(name).to_string_lossy().into_owned();
            AMediaCodec_releaseName(self.0.as_ptr(), name);
            Some(text)
        }
    }
}

impl Drop for Codec {
    fn drop(&mut self) {
        // SAFETY: ours, deleted once; stopping one that never ran is harmless.
        unsafe {
            AMediaCodec_stop(self.0.as_ptr());
            AMediaCodec_delete(self.0.as_ptr());
        }
    }
}

pub struct MediaCodec {
    identity: String,
}

impl MediaCodec {
    pub fn find() -> Result<Self, CodecError> {
        let name = Codec::new()?.name().unwrap_or_else(|| "unknown".into());
        Ok(Self { identity: format!("h264 {name} {SETTINGS_VERSION}") })
    }
}

impl VideoCodec for MediaCodec {
    fn identity(&self) -> String {
        self.identity.clone()
    }

    fn encoder(&self, format: &VideoFormat) -> Result<Box<dyn PieceEncoder>, CodecError> {
        // "Flexible" lets the phone choose; some only know an exact name.
        let mut answer = Err(failed("This phone cannot encode video of this size."));
        for colour in [COLOUR_FLEXIBLE, COLOUR_MIXED, COLOUR_PLANAR] {
            answer = Encoder::new(format, colour);
            if answer.is_ok() {
                break;
            }
        }
        Ok(Box::new(answer?))
    }

    fn film(
        &self,
        file: &Path,
        format: &VideoFormat,
        setup: &[Vec<u8>],
    ) -> Result<Box<dyn FilmFile>, CodecError> {
        Ok(Box::new(Mp4::new(file, format, setup)?))
    }
}

struct Encoder {
    codec: Codec,
    layout: Layout,
    rate: FrameRate,
    pushed: u64,
    piece: EncodedPiece,
    ended: bool,
}

impl Encoder {
    fn new(f: &VideoFormat, colour: i32) -> Result<Self, CodecError> {
        let codec = Codec::new()?;
        let mut format = Format::new()?;
        format.describe(f);
        format.whole(c"color-format", colour);
        format.whole(c"bitrate", f.bits_per_second as i32);
        // Only the first frame of a piece is whole unless the encoder decides
        // otherwise; no frame may refer to a later one.
        format.whole(c"i-frame-interval", 10);
        format.whole(c"max-bframes", 0);
        format.whole(c"priority", 1); // not in real time: take the time needed
        let c = codec.0.as_ptr();
        // SAFETY: codec and format live; no surface and no protection are allowed.
        let layout = unsafe {
            check(
                AMediaCodec_configure(
                    c,
                    format.0.as_ptr(),
                    null_mut(),
                    null_mut(),
                    CONFIGURE_ENCODE,
                ),
                "The video encoder refused the format",
            )?;
            let input = Format::own(AMediaCodec_getInputFormat(c))?;
            check(AMediaCodec_start(c), "The video encoder did not start")?;
            layout(&input, f, colour)
        };
        let piece = EncodedPiece { setup: Vec::new(), packets: Vec::new() };
        Ok(Self { codec, layout, rate: f.rate, pushed: 0, piece, ended: false })
    }

    /// A free input buffer. Meanwhile finished frames are taken out, because
    /// an encoder may have no free input until its output is taken.
    fn input(&mut self) -> Result<usize, CodecError> {
        let begun = Instant::now();
        loop {
            // SAFETY: the codec runs.
            let index = unsafe { AMediaCodec_dequeueInputBuffer(self.codec.0.as_ptr(), WAIT_US) };
            if let Ok(index) = usize::try_from(index) {
                return Ok(index);
            }
            if index != TRY_LATER {
                return Err(failed("The video encoder stopped working."));
            }
            self.take(0)?;
            if begun.elapsed() > PATIENCE {
                return Err(failed("The video encoder does not answer."));
            }
        }
    }

    fn send(&mut self, index: usize, size: usize, flags: u32) -> Result<(), CodecError> {
        let time_us = self.rate.frame_start_ns(self.pushed) / 1000;
        // SAFETY: the index was just given to us and not more than its size is used.
        let status = unsafe {
            AMediaCodec_queueInputBuffer(self.codec.0.as_ptr(), index, 0, size, time_us, flags)
        };
        check(status, "The video encoder did not take a frame")
    }

    /// Takes out what is finished. False when nothing was there.
    fn take(&mut self, wait_us: i64) -> Result<bool, CodecError> {
        let c = self.codec.0.as_ptr();
        let mut info = BufferInfo::default();
        // SAFETY: the codec runs and the info lives through the call.
        let index = unsafe { AMediaCodec_dequeueOutputBuffer(c, &mut info, wait_us) };
        let index = match index {
            TRY_LATER => return Ok(false),
            FORMAT_CHANGED => {
                // SAFETY: the codec runs; the format becomes ours.
                let format = Format::own(unsafe { AMediaCodec_getOutputFormat(c) })?;
                self.piece.setup = SETUP_NAMES.iter().filter_map(|n| format.block(n)).collect();
                return Ok(true);
            }
            BUFFERS_CHANGED => return Ok(true),
            i => usize::try_from(i).map_err(|_| failed("The video encoder stopped working."))?,
        };
        let mut room = 0;
        // SAFETY: the buffer is ours until released; the range is checked first.
        let data = unsafe {
            let start = AMediaCodec_getOutputBuffer(c, index, &mut room);
            let (offset, size) = (info.offset.max(0) as usize, info.size.max(0) as usize);
            let data = (!start.is_null() && offset.saturating_add(size) <= room)
                .then(|| core::slice::from_raw_parts(start.add(offset), size).to_vec());
            AMediaCodec_releaseOutputBuffer(c, index, false);
            data
        };
        let data = data.ok_or_else(|| failed("The video encoder gave a broken frame."))?;
        if info.flags & FLAG_PARTIAL != 0 {
            return Err(failed("The video encoder gives frames in parts."));
        }
        // Setup also comes in the format, which is where we take it from.
        if info.flags & FLAG_SETUP == 0 && !data.is_empty() {
            self.piece.packets.push(Packet { data, whole: info.flags & FLAG_WHOLE != 0 });
        }
        self.ended |= info.flags & FLAG_END != 0;
        Ok(true)
    }
}

/// How the encoder wants its input. Some phones leave out the numbers; then the
/// picture is packed without gaps.
fn layout(input: &Format, f: &VideoFormat, asked: i32) -> Layout {
    let size = |name, least: u32| {
        input.get(name).and_then(|v| u32::try_from(v).ok()).map_or(least, |v| v.max(least)) as usize
    };
    let colour = input.get(c"color-format").unwrap_or(asked);
    Layout {
        stride: size(c"stride", f.width),
        slice_height: size(c"slice-height", f.height),
        // Flexible without a further word means mixed on every known phone.
        mixed: colour != COLOUR_PLANAR,
    }
}

impl PieceEncoder for Encoder {
    fn push(&mut self, picture: &Picture) -> Result<(), CodecError> {
        let index = self.input()?;
        let (width, height) = (picture.width as usize, picture.height as usize);
        let mut room = 0;
        // SAFETY: the buffer is ours until queued and has `room` bytes.
        let written = unsafe {
            let start = AMediaCodec_getInputBuffer(self.codec.0.as_ptr(), index, &mut room);
            !start.is_null() && {
                let buffer = core::slice::from_raw_parts_mut(start, room);
                to_video(&picture.pixels, width, height, self.layout, buffer)
            }
        };
        if !written {
            return Err(failed("The video encoder's memory does not fit the picture."));
        }
        // Some encoders insist on the full size including the gaps.
        let full = self.layout.stride * self.layout.slice_height * 3 / 2;
        self.send(index, full.min(room), 0)?;
        self.pushed += 1;
        while self.take(0)? {}
        Ok(())
    }

    fn finish(mut self: Box<Self>) -> Result<EncodedPiece, CodecError> {
        let index = self.input()?;
        self.send(index, 0, FLAG_END)?;
        let begun = Instant::now();
        while !self.ended {
            if !self.take(WAIT_US)? && begun.elapsed() > PATIENCE {
                return Err(failed("The video encoder does not finish."));
            }
        }
        if self.piece.setup.is_empty() {
            return Err(failed("The video encoder did not describe its video."));
        }
        Ok(self.piece)
    }
}

struct Muxer(NonNull<AMediaMuxer>);

impl Drop for Muxer {
    fn drop(&mut self) {
        // SAFETY: ours, deleted once.
        unsafe { AMediaMuxer_delete(self.0.as_ptr()) };
    }
}

struct Mp4 {
    // Before the file: the muxer must be gone when the file is closed.
    muxer: Option<Muxer>,
    file: Option<File>,
    track: usize,
    rate: FrameRate,
    frames: u64,
    unfinished: PathBuf,
    target: PathBuf,
}

impl Mp4 {
    fn new(target: &Path, f: &VideoFormat, setup: &[Vec<u8>]) -> Result<Self, CodecError> {
        let folder = target.parent().ok_or_else(|| failed("The film has no folder."))?;
        fs::create_dir_all(folder).map_err(|e| file_problem(&e))?;
        let unfinished = target.with_extension("part");
        let file = File::options()
            .read(true)
            .write(true)
            .create(true)
            .truncate(true)
            .open(&unfinished)
            .map_err(|e| file_problem(&e))?;
        // From here on, dropping clears the unfinished file away.
        let mut mp4 = Self {
            muxer: None,
            file: Some(file),
            track: 0,
            rate: f.rate,
            frames: 0,
            unfinished,
            target: target.into(),
        };
        let mut format = Format::new()?;
        format.describe(f);
        for (name, data) in SETUP_NAMES.iter().zip(setup) {
            // SAFETY: Android copies the bytes.
            unsafe {
                AMediaFormat_setBuffer(
                    format.0.as_ptr(),
                    name.as_ptr(),
                    data.as_ptr().cast(),
                    data.len(),
                );
            }
        }
        let fd = mp4.file.as_ref().map_or(-1, AsRawFd::as_raw_fd);
        // SAFETY: the file stays open until after the muxer is deleted.
        unsafe {
            let muxer = NonNull::new(AMediaMuxer_new(fd, MPEG4))
                .map(Muxer)
                .ok_or_else(|| failed("The film file could not be started."))?;
            let track = AMediaMuxer_addTrack(muxer.0.as_ptr(), format.0.as_ptr());
            mp4.track = usize::try_from(track)
                .map_err(|_| failed("The film file does not take this video."))?;
            check(AMediaMuxer_start(muxer.0.as_ptr()), "The film file did not start")?;
            mp4.muxer = Some(muxer);
        }
        Ok(mp4)
    }
}

fn file_problem(e: &std::io::Error) -> CodecError {
    CodecError(match e.kind() {
        std::io::ErrorKind::StorageFull => "The storage is full.".into(),
        kind => format!("The storage answered: {kind}."),
    })
}

impl FilmFile for Mp4 {
    fn add(&mut self, piece: &EncodedPiece) -> Result<(), CodecError> {
        let Some(muxer) = &self.muxer else { return Err(failed("The film file is closed.")) };
        for p in &piece.packets {
            let info = BufferInfo {
                offset: 0,
                size: i32::try_from(p.data.len()).map_err(|_| failed("A frame is too large."))?,
                time_us: (self.rate.frame_start_ns(self.frames) / 1000) as i64,
                flags: if p.whole { FLAG_WHOLE } else { 0 },
            };
            // SAFETY: data and info live through the call.
            let status = unsafe {
                AMediaMuxer_writeSampleData(muxer.0.as_ptr(), self.track, p.data.as_ptr(), &info)
            };
            check(status, "The film file did not take a frame; the storage may be full")?;
            self.frames += 1;
        }
        Ok(())
    }

    fn finish(mut self: Box<Self>) -> Result<(), CodecError> {
        let Some(muxer) = self.muxer.take() else {
            return Err(failed("The film file is closed."));
        };
        // SAFETY: started in new().
        let status = unsafe { AMediaMuxer_stop(muxer.0.as_ptr()) };
        check(status, "The film file could not be finished; the storage may be full")?;
        drop(muxer);
        if let Some(file) = self.file.take() {
            file.sync_all().map_err(|e| file_problem(&e))?;
        }
        fs::rename(&self.unfinished, &self.target).map_err(|e| file_problem(&e))
    }
}

impl Drop for Mp4 {
    fn drop(&mut self) {
        self.muxer = None;
        self.file = None;
        // After a good end the name is gone already.
        let _ = fs::remove_file(&self.unfinished);
    }
}
