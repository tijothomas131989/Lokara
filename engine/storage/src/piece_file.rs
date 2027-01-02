//! The file of one piece:
//! mark, fingerprint, setup parts, packets, and a checksum of all before it.

use lokara_application::fingerprint::Fingerprint;
use lokara_application::ports::{EncodedPiece, Packet};

const MARK: &[u8; 8] = b"LKPIECE1";
const CHECKSUM: usize = 32;

pub fn write(id: &Fingerprint, piece: &EncodedPiece) -> Option<Vec<u8>> {
    let size: usize = piece.packets.iter().map(|p| p.data.len() + 5).sum();
    let mut out = Vec::with_capacity(size + 1024);
    out.extend_from_slice(MARK);
    out.extend_from_slice(id.bytes());
    let number = |out: &mut Vec<u8>, n: usize| -> Option<()> {
        out.extend_from_slice(&u32::try_from(n).ok()?.to_le_bytes());
        Some(())
    };
    number(&mut out, piece.setup.len())?;
    for part in &piece.setup {
        number(&mut out, part.len())?;
        out.extend_from_slice(part);
    }
    number(&mut out, piece.packets.len())?;
    for p in &piece.packets {
        out.push(u8::from(p.whole));
        number(&mut out, p.data.len())?;
        out.extend_from_slice(&p.data);
    }
    let sum = blake3::hash(&out);
    out.extend_from_slice(sum.as_bytes());
    Some(out)
}

/// Nothing when the file is damaged, cut off or belongs to another piece.
pub fn read(file: &[u8], id: &Fingerprint) -> Option<EncodedPiece> {
    let (content, sum) = file.split_at_checked(file.len().checked_sub(CHECKSUM)?)?;
    if blake3::hash(content).as_bytes() != sum {
        return None;
    }
    let mut rest = content.strip_prefix(MARK)?.strip_prefix(id.bytes())?;
    let mut setup = Vec::new();
    for _ in 0..number(&mut rest)? {
        setup.push(block(&mut rest)?.to_vec());
    }
    let mut packets = Vec::new();
    for _ in 0..number(&mut rest)? {
        let (&[whole], after) = rest.split_first_chunk::<1>()?;
        rest = after;
        packets.push(Packet { data: block(&mut rest)?.to_vec(), whole: whole == 1 });
    }
    rest.is_empty().then_some(EncodedPiece { setup, packets })
}

fn number(rest: &mut &[u8]) -> Option<u32> {
    let (bytes, after) = rest.split_first_chunk::<4>()?;
    *rest = after;
    Some(u32::from_le_bytes(*bytes))
}

fn block<'a>(rest: &mut &'a [u8]) -> Option<&'a [u8]> {
    let length = number(rest)? as usize;
    let (bytes, after) = rest.split_at_checked(length)?;
    *rest = after;
    Some(bytes)
}
