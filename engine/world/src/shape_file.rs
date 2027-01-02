//! Reads the shapes that `scripts/make_materials.py` writes: plain numbers,
//! little end first. `Scene::check` looks at the meaning of the numbers; here
//! only the file itself can be wrong.

use core::fmt;
use lokara_domain::scene::{MAX_VERTICES, Mesh};

const MAGIC: &[u8] = b"LKSHAPE1";
const MAX_SHAPES: usize = 256;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DamagedFile;

impl fmt::Display for DamagedFile {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("A plant's shape file is damaged.")
    }
}

impl std::error::Error for DamagedFile {}

struct Reader<'a>(&'a [u8]);

impl<'a> Reader<'a> {
    fn take(&mut self, bytes: usize) -> Result<&'a [u8], DamagedFile> {
        let (taken, rest) = self.0.split_at_checked(bytes).ok_or(DamagedFile)?;
        self.0 = rest;
        Ok(taken)
    }

    fn count(&mut self, most: usize) -> Result<usize, DamagedFile> {
        let [n] = self.rows(1, u32::from_le_bytes)?[0];
        if (1..=most).contains(&(n as usize)) { Ok(n as usize) } else { Err(DamagedFile) }
    }

    fn rows<T: Copy + Default, const N: usize>(
        &mut self,
        rows: usize,
        read: fn([u8; 4]) -> T,
    ) -> Result<Vec<[T; N]>, DamagedFile> {
        let bytes = self.take(rows * N * 4)?;
        let row = |words: &[[u8; 4]]| {
            let mut values = [T::default(); N];
            for (v, b) in values.iter_mut().zip(words) {
                *v = read(*b);
            }
            values
        };
        Ok(bytes.as_chunks::<4>().0.chunks(N).map(row).collect())
    }
}

pub fn read(file: &[u8]) -> Result<Vec<Mesh>, DamagedFile> {
    let mut r = Reader(file);
    if r.take(MAGIC.len())? != MAGIC {
        return Err(DamagedFile);
    }
    let shapes = (0..r.count(MAX_SHAPES)?)
        .map(|_| {
            let (points, triangles) = (r.count(MAX_VERTICES)?, r.count(MAX_VERTICES)?);
            Ok(Mesh {
                positions: r.rows(points, f32::from_le_bytes)?,
                normals: r.rows(points, f32::from_le_bytes)?,
                uvs: r.rows(points, f32::from_le_bytes)?,
                triangles: r.rows(triangles, u32::from_le_bytes)?,
                openness: Vec::new(),
            })
        })
        .collect::<Result<Vec<_>, _>>()?;
    if r.0.is_empty() { Ok(shapes) } else { Err(DamagedFile) }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn file() -> Vec<u8> {
        let mut f = MAGIC.to_vec();
        for n in [1u32, 3, 1] {
            f.extend(n.to_le_bytes());
        }
        (0..24).for_each(|i| f.extend((i as f32).to_le_bytes()));
        (0..3u32).for_each(|i| f.extend(i.to_le_bytes()));
        f
    }

    #[test]
    fn reads_what_was_written() {
        let m = &read(&file()).unwrap()[0];
        assert_eq!(m.positions[2], [6.0, 7.0, 8.0]);
        assert_eq!(m.uvs[2], [22.0, 23.0]);
        assert_eq!(m.triangles, [[0, 1, 2]]);
    }

    #[test]
    fn refuses_every_cut_and_every_impossible_count() {
        let good = file();
        for end in 0..good.len() {
            assert_eq!(read(&good[..end]).err(), Some(DamagedFile), "cut at {end}");
        }
        assert!(read(&[good.clone(), vec![0]].concat()).is_err());
        for at in [8, 12, 16] {
            let mut bad = good.clone();
            bad[at..at + 4].fill(0xFF);
            assert!(read(&bad).is_err());
            bad[at..at + 4].fill(0);
            assert!(read(&bad).is_err());
        }
    }
}
