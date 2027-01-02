//! Finished pieces of film as files.
//!
//! A file is written under another name, forced onto the storage chip and only
//! then given its real name. So a file with the real name is complete, even
//! after an empty battery. A checksum finds damage that happens later.

mod piece_file;

use lokara_application::fingerprint::Fingerprint;
use lokara_application::ports::{EncodedPiece, PieceStore, StoreError};
use std::fs::{self, File};
use std::io::{self, ErrorKind, Write};
use std::path::{Path, PathBuf};

const FINISHED: &str = "piece";
const UNFINISHED: &str = "part";

pub struct PieceFolder {
    folder: PathBuf,
}

impl PieceFolder {
    /// Opens the folder, making it if needed, and clears away what a crash
    /// left half written.
    pub fn open(folder: impl Into<PathBuf>) -> Result<Self, StoreError> {
        let folder = folder.into();
        let prepare = || -> io::Result<()> {
            fs::create_dir_all(&folder)?;
            for entry in fs::read_dir(&folder)? {
                let path = entry?.path();
                if path.extension().is_some_and(|e| e == UNFINISHED) {
                    fs::remove_file(path)?;
                }
            }
            Ok(())
        };
        prepare().map_err(problem)?;
        Ok(Self { folder })
    }

    fn path(&self, id: &Fingerprint, kind: &str) -> PathBuf {
        self.folder.join(format!("{id}.{kind}"))
    }

    fn write(&self, id: &Fingerprint, bytes: &[u8]) -> io::Result<()> {
        let (part, done) = (self.path(id, UNFINISHED), self.path(id, FINISHED));
        let result = write_through(&part, bytes)
            .and_then(|()| fs::rename(&part, &done))
            // The new name itself must reach the storage chip too.
            .and_then(|()| File::open(&self.folder)?.sync_all());
        if result.is_err() {
            let _ = fs::remove_file(&part);
        }
        result
    }
}

fn write_through(path: &Path, bytes: &[u8]) -> io::Result<()> {
    let mut file = File::create(path)?;
    file.write_all(bytes)?;
    file.sync_all()
}

/// Words for people, without paths.
fn problem(e: io::Error) -> StoreError {
    StoreError(match e.kind() {
        ErrorKind::StorageFull | ErrorKind::QuotaExceeded => "The storage is full.".into(),
        ErrorKind::PermissionDenied => "The app may not write there.".into(),
        kind => format!("The storage answered: {kind}."),
    })
}

impl PieceStore for PieceFolder {
    fn load(&self, id: &Fingerprint) -> Option<EncodedPiece> {
        piece_file::read(&fs::read(self.path(id, FINISHED)).ok()?, id)
    }

    fn save(&self, id: &Fingerprint, piece: &EncodedPiece) -> Result<(), StoreError> {
        let bytes = piece_file::write(id, piece)
            .ok_or_else(|| StoreError("The piece is too large.".into()))?;
        self.write(id, &bytes).map_err(problem)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use lokara_application::ports::Packet;

    /// A folder of its own for every test, gone afterwards.
    struct Temporary(PathBuf);

    impl Temporary {
        fn new(name: &str) -> Self {
            let path = std::env::temp_dir().join(format!("lokara-{name}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&path);
            Self(path)
        }
    }

    impl Drop for Temporary {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn id(n: u8) -> Fingerprint {
        Fingerprint::from_bytes([n; 32])
    }

    fn piece() -> EncodedPiece {
        let packet = |n: usize| Packet { data: vec![n as u8; n * 100], whole: n == 1 };
        EncodedPiece { setup: vec![vec![1, 2, 3], vec![]], packets: (1..9).map(packet).collect() }
    }

    #[test]
    fn gives_back_what_was_saved_also_after_a_restart() {
        let t = Temporary::new("back");
        PieceFolder::open(&t.0).unwrap().save(&id(1), &piece()).unwrap();
        let s = PieceFolder::open(&t.0).unwrap();
        assert_eq!(s.load(&id(1)), Some(piece()));
        assert_eq!(s.load(&id(2)), None);
    }

    #[test]
    fn damage_is_found_wherever_it_is() {
        let t = Temporary::new("damage");
        let s = PieceFolder::open(&t.0).unwrap();
        s.save(&id(1), &piece()).unwrap();
        let path = s.path(&id(1), FINISHED);
        let good = fs::read(&path).unwrap();
        for i in (0..good.len()).step_by(7) {
            let mut bad = good.clone();
            bad[i] ^= 0x10;
            fs::write(&path, &bad).unwrap();
            assert_eq!(s.load(&id(1)), None, "byte {i}");
        }
        for length in [0, 8, 40, good.len() - 1] {
            fs::write(&path, &good[..length]).unwrap();
            assert_eq!(s.load(&id(1)), None, "length {length}");
        }
        // A piece under the wrong name would put wrong pictures into a film.
        fs::write(s.path(&id(2), FINISHED), &good).unwrap();
        assert_eq!(s.load(&id(2)), None);
        // Saving again repairs it.
        s.save(&id(1), &piece()).unwrap();
        assert_eq!(s.load(&id(1)), Some(piece()));
    }

    #[test]
    fn half_written_files_are_cleared_away_and_nothing_else() {
        let t = Temporary::new("half");
        PieceFolder::open(&t.0).unwrap().save(&id(1), &piece()).unwrap();
        fs::write(t.0.join("x.part"), b"half").unwrap();
        fs::write(t.0.join("note.txt"), b"mine").unwrap();
        let s = PieceFolder::open(&t.0).unwrap();
        assert!(!t.0.join("x.part").exists());
        assert!(t.0.join("note.txt").exists());
        assert!(s.load(&id(1)).is_some());
    }

    #[test]
    fn a_folder_that_cannot_be_used_is_told() {
        let t = Temporary::new("file");
        fs::write(&t.0, b"a file, not a folder").unwrap();
        assert!(PieceFolder::open(&t.0).is_err());
        fs::remove_file(&t.0).unwrap();
    }
}
