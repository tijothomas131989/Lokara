//! Ground height as a small grid, for keeping cameras (later also people)
//! above the land without asking the generator again.

use glam::Vec2;

#[derive(Clone, Debug, PartialEq)]
pub struct HeightGrid {
    half_size_m: f32,
    side: usize,
    heights: Vec<f32>,
}

impl HeightGrid {
    /// Samples `height` on a square of `side` x `side` points around the centre.
    pub fn sample(half_size_m: f32, side: usize, height: impl Fn(Vec2) -> f32) -> Option<Self> {
        if !(half_size_m > 0.0 && half_size_m.is_finite() && (2..=2049).contains(&side)) {
            return None;
        }
        let line = |i: usize| (i as f32 / (side - 1) as f32 * 2.0 - 1.0) * half_size_m;
        let heights: Vec<f32> =
            (0..side * side).map(|i| height(Vec2::new(line(i % side), line(i / side)))).collect();
        heights.iter().all(|h| h.is_finite()).then_some(Self { half_size_m, side, heights })
    }

    /// Height between the points; beyond the edge, the height of the edge.
    pub fn at(&self, place: Vec2) -> f32 {
        let last = (self.side - 1) as f32;
        let p = ((place / self.half_size_m + Vec2::ONE) * 0.5 * last)
            .clamp(Vec2::ZERO, Vec2::splat(last));
        let (x, y) = ((p.x as usize).min(self.side - 2), (p.y as usize).min(self.side - 2));
        let (fx, fy) = (p.x - x as f32, p.y - y as f32);
        let h = |dx: usize, dy: usize| self.heights[(y + dy) * self.side + x + dx];
        let near = h(0, 0) * (1.0 - fx) + h(1, 0) * fx;
        let far = h(0, 1) * (1.0 - fx) + h(1, 1) * fx;
        near * (1.0 - fy) + far * fy
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn follows_a_slope_and_stops_at_the_edge() {
        let g = HeightGrid::sample(10.0, 21, |p| p.x * 2.0 + p.y).unwrap();
        assert!((g.at(Vec2::new(3.3, -4.7)) - 1.9).abs() < 1e-4);
        assert!((g.at(Vec2::new(500.0, 0.0)) - 20.0).abs() < 1e-4);
        assert!(HeightGrid::sample(10.0, 3, |_| f32::NAN).is_none());
        assert!(HeightGrid::sample(0.0, 3, |_| 0.0).is_none());
    }
}
