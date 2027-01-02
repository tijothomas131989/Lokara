//! From the picture's red, green and blue to what video encoders take:
//! brightness for every point, colour for every 2 x 2 points (BT.709, video
//! range, the standard for HD film).

/// How the encoder wants its memory laid out. Rows may be longer than the
/// picture, and the colour part may begin later than the picture ends.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Layout {
    pub stride: usize,
    pub slice_height: usize,
    /// Blue and red mixed in one plane, or each in its own.
    pub mixed: bool,
}

impl Layout {
    /// The least memory that holds a picture of this size. Sides are even.
    pub fn bytes(&self, width: usize, height: usize) -> usize {
        let brightness = self.stride * self.slice_height;
        if self.mixed {
            brightness + self.stride * (height / 2 - 1) + width
        } else {
            let (row, rows) = (self.stride / 2, self.slice_height / 2);
            brightness + row * rows + row * (height / 2 - 1) + width / 2
        }
    }
}

// Whole numbers with 16 bits behind the point.
const ONE: f64 = 65536.0;
const KR: f64 = 0.2126;
const KB: f64 = 0.0722;
const KG: f64 = 1.0 - KR - KB;
const Y: [i32; 3] = scaled([KR, KG, KB], 219.0 / 255.0);
const U: [i32; 3] = scaled([-KR, -KG, 1.0 - KB], 224.0 / 255.0 / (2.0 * (1.0 - KB)));
const V: [i32; 3] = scaled([1.0 - KR, -KG, -KB], 224.0 / 255.0 / (2.0 * (1.0 - KR)));

const fn scaled(k: [f64; 3], by: f64) -> [i32; 3] {
    [round(k[0] * by * ONE), round(k[1] * by * ONE), round(k[2] * by * ONE)]
}

const fn round(v: f64) -> i32 {
    (if v < 0.0 { v - 0.5 } else { v + 0.5 }) as i32
}

fn mix(k: [i32; 3], r: i32, g: i32, b: i32) -> i32 {
    k[0] * r + k[1] * g + k[2] * b
}

/// False when the sizes do not fit together; then nothing is written.
pub fn to_video(rgba: &[u8], width: usize, height: usize, layout: Layout, out: &mut [u8]) -> bool {
    let fits = width >= 2
        && height >= 2
        && width.is_multiple_of(2)
        && height.is_multiple_of(2)
        && rgba.len() == width * height * 4
        && layout.stride >= width
        && layout.slice_height >= height
        && (layout.mixed
            || (layout.stride.is_multiple_of(2) && layout.slice_height.is_multiple_of(2)))
        && out.len() >= layout.bytes(width, height);
    if !fits {
        return false;
    }
    let (light, colour) = out.split_at_mut(layout.stride * layout.slice_height);
    let (points, _) = rgba.as_chunks::<4>();
    for (row, line) in points.chunks_exact(width).zip(light.chunks_mut(layout.stride)) {
        for (p, y) in row.iter().zip(line) {
            let [r, g, b] = [p[0], p[1], p[2]].map(i32::from);
            *y = (16 + ((mix(Y, r, g, b) + 32768) >> 16)) as u8;
        }
    }
    let red_plane = layout.stride / 2 * (layout.slice_height / 2);
    for (j, rows) in points.chunks_exact(width * 2).enumerate() {
        let (upper, lower) = rows.split_at(width);
        for i in 0..width / 2 {
            let mut sum = [0i32; 3];
            for p in [upper[2 * i], upper[2 * i + 1], lower[2 * i], lower[2 * i + 1]] {
                for (s, v) in sum.iter_mut().zip(p) {
                    *s += i32::from(v);
                }
            }
            let [r, g, b] = sum;
            // The sum of four points, hence two bits more.
            let part = |k| (128 + ((mix(k, r, g, b) + (1 << 17)) >> 18)).clamp(16, 240) as u8;
            if layout.mixed {
                let at = j * layout.stride + 2 * i;
                colour[at] = part(U);
                colour[at + 1] = part(V);
            } else {
                let at = j * (layout.stride / 2) + i;
                colour[at] = part(U);
                colour[red_plane + at] = part(V);
            }
        }
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    const MIXED: Layout = Layout { stride: 4, slice_height: 2, mixed: true };

    fn flat(c: [u8; 3]) -> [u8; 3] {
        let rgba = [c[0], c[1], c[2], 255].repeat(8);
        let mut out = vec![0; MIXED.bytes(4, 2)];
        assert!(to_video(&rgba, 4, 2, MIXED, &mut out));
        assert!(out[..8].iter().all(|y| *y == out[0]));
        [out[0], out[8], out[9]]
    }

    #[test]
    fn known_colours_become_the_values_of_the_standard() {
        assert_eq!(flat([0, 0, 0]), [16, 128, 128]);
        assert_eq!(flat([255, 255, 255]), [235, 128, 128]);
        assert_eq!(flat([255, 0, 0]), [63, 102, 240]);
        assert_eq!(flat([0, 255, 0]), [173, 42, 26]);
        assert_eq!(flat([0, 0, 255]), [32, 240, 118]);
    }

    #[test]
    fn grey_has_no_colour() {
        for v in 0..=255 {
            let [_, u, r] = flat([v; 3]);
            assert_eq!([u, r], [128, 128], "grey {v}");
        }
    }

    #[test]
    fn long_rows_and_separate_planes_land_in_the_right_place() {
        // Left half red, right half blue.
        let (red, blue) = ([255, 0, 0, 255], [0, 0, 255, 255]);
        let rgba = [red, red, blue, blue].concat().repeat(4);
        let layout = Layout { stride: 8, slice_height: 6, mixed: false };
        let mut out = vec![1; layout.bytes(4, 4)];
        assert!(to_video(&rgba, 4, 4, layout, &mut out));
        assert_eq!(out[..8], [63, 63, 32, 32, 1, 1, 1, 1]);
        assert_eq!(out[3 * 8..3 * 8 + 4], [63, 63, 32, 32]);
        assert_eq!(out[48..52], [102, 240, 1, 1]);
        assert_eq!(out[52..54], [102, 240]);
        assert_eq!(out[48 + 12..48 + 14], [240, 118]);
        assert_eq!(out[48 + 16..], [240, 118]);
    }

    #[test]
    fn wrong_sizes_write_nothing() {
        let mut out = vec![9; 11];
        assert!(!to_video(&[0; 32], 4, 2, MIXED, &mut out[..11]));
        assert!(!to_video(&[0; 31], 4, 2, MIXED, &mut out));
        assert!(!to_video(&[0; 24], 3, 2, MIXED, &mut out));
        assert!(out.iter().all(|v| *v == 9));
    }
}
