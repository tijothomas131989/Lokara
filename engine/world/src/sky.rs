//! Clear-sky light calculated from the sun's height: sunlight scattered once
//! by air and haze (Rayleigh and Mie). Good for day and golden hour; photo
//! skies add real clouds later.

use glam::Vec3;
use lokara_domain::scene::{Sky, Sun};

const PI: f32 = core::f32::consts::PI;
const EARTH: f32 = 6_360_000.0;
const AIR_TOP: f32 = 6_420_000.0;
const AIR_BLUE: Vec3 = Vec3::new(5.8e-6, 13.5e-6, 33.1e-6);
const AIR_FADE: f32 = 7_994.0;
const DUST_FADE: f32 = 1_200.0;
/// Sunlight above the atmosphere, in lux.
const SPACE_LUX: f32 = 128_000.0;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SkySettings {
    /// Height of the sun above the horizon, in radians.
    pub sun_height: f32,
    /// Compass direction of the sun, in radians from +Z towards +X.
    pub sun_heading: f32,
    /// 1 is clean air, 5 is a hazy day.
    pub dust: f32,
}

pub struct SkyLight {
    pub sky: Sky,
    pub sun: Sun,
    /// Colour and brightness of far-away haze, matching the sky.
    pub to_sun: Vec3,
}

/// Distance along a ray to a sphere around the earth's centre.
fn leave(origin: Vec3, direction: Vec3, radius: f32) -> Option<f32> {
    let b = origin.dot(direction);
    let c = origin.length_squared() - radius * radius;
    let d = b * b - c;
    (d >= 0.0).then(|| -b + libm::sqrtf(d)).filter(|t| *t > 0.0)
}

/// Air and dust passed through on the way to the sun.
fn depth_to(origin: Vec3, direction: Vec3, steps: u32) -> (f32, f32) {
    let Some(length) = leave(origin, direction, AIR_TOP) else { return (0.0, 0.0) };
    let step = length / steps as f32;
    let (mut air, mut dust) = (0.0, 0.0);
    for i in 0..steps {
        let h = ((origin + direction * (i as f32 + 0.5) * step).length() - EARTH).max(0.0);
        air += libm::expf(-h / AIR_FADE) * step;
        dust += libm::expf(-h / DUST_FADE) * step;
    }
    (air, dust)
}

fn left_over(air: f32, dust: f32, dust_amount: f32) -> Vec3 {
    let t = AIR_BLUE * air + Vec3::splat(1.1 * dust_amount * dust);
    Vec3::new(libm::expf(-t.x), libm::expf(-t.y), libm::expf(-t.z))
}

/// Light arriving from one direction, for sunlight of strength 1.
fn radiance(view: Vec3, to_sun: Vec3, dust_amount: f32) -> Vec3 {
    const STEPS: u32 = 20;
    let origin = Vec3::new(0.0, EARTH + 50.0, 0.0);
    let Some(length) = leave(origin, view, AIR_TOP) else { return Vec3::ZERO };
    let step = length / STEPS as f32;
    let (mut air, mut dust) = (0.0, 0.0);
    let (mut from_air, mut from_dust) = (Vec3::ZERO, Vec3::ZERO);
    for i in 0..STEPS {
        let p = origin + view * (i as f32 + 0.5) * step;
        let h = (p.length() - EARTH).max(0.0);
        let here_air = libm::expf(-h / AIR_FADE) * step;
        let here_dust = libm::expf(-h / DUST_FADE) * step;
        air += here_air;
        dust += here_dust;
        let (sun_air, sun_dust) = depth_to(p, to_sun, 6);
        let light = left_over(air + sun_air, dust + sun_dust, dust_amount);
        from_air += light * here_air;
        from_dust += light * here_dust;
    }
    let mu = view.dot(to_sun);
    let g = 0.76_f32;
    let air_phase = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
    let dust_phase = 3.0 / (8.0 * PI) * ((1.0 - g * g) * (1.0 + mu * mu))
        / ((2.0 + g * g) * libm::powf(1.0 + g * g - 2.0 * g * mu, 1.5));
    from_air * AIR_BLUE * air_phase + from_dust * dust_amount * dust_phase
}

fn luminance(c: Vec3) -> f32 {
    c.dot(Vec3::new(0.2126, 0.7152, 0.0722))
}

/// Direction of a pixel, as in photographed skies: row 0 is straight up, the
/// middle looks along +Z, and the picture continues to the right, towards -X.
fn direction_of(x: f32, y: f32) -> Vec3 {
    let (heading, down) = ((x - 0.5) * 2.0 * PI, y * PI);
    let s = libm::sinf(down);
    Vec3::new(-libm::sinf(heading) * s, libm::cosf(down), libm::cosf(heading) * s)
}

pub fn clear_sky(settings: SkySettings, width: u32) -> SkyLight {
    let height = width / 2;
    let sun_height = settings.sun_height.clamp(0.02, PI / 2.0);
    let c = libm::cosf(sun_height);
    let to_sun = Vec3::new(
        libm::sinf(settings.sun_heading) * c,
        libm::sinf(sun_height),
        libm::cosf(settings.sun_heading) * c,
    );
    let dust = settings.dust.clamp(0.1, 10.0) * 4.0e-6;
    let mut pixels = Vec::with_capacity((width * height) as usize);
    let mut level = Vec3::ZERO;
    for y in 0..height {
        let v = (y as f32 + 0.5) / height as f32;
        let area = libm::sinf(v * PI) * (PI / height as f32) * (2.0 * PI / width as f32);
        for x in 0..width {
            let d = direction_of((x as f32 + 0.5) / width as f32, v);
            if d.y > 0.0 {
                // The lowest 2 degrees are held, where a flat-earth step count is too coarse.
                let r = radiance(Vec3::new(d.x, d.y.max(0.035), d.z).normalize(), to_sun, dust);
                level += r * d.y * area;
                pixels.push(r);
            } else {
                pixels.push(Vec3::ZERO);
            }
        }
    }
    let (air, haze) = depth_to(Vec3::new(0.0, EARTH + 50.0, 0.0), to_sun, 24);
    let sun_color = left_over(air, haze, dust);
    // Light that scatters more than once adds roughly 30 % to a clear sky.
    let sky_lux = luminance(level) * SPACE_LUX * 1.3;
    let ground = (level + sun_color * to_sun.y) * 0.18 / PI;
    let scale = 1.0 / luminance(level).max(1e-12);
    for (i, p) in pixels.iter_mut().enumerate() {
        let v = (i as u32 / width) as f32 + 0.5;
        if v > height as f32 / 2.0 {
            *p = ground; // light reflected by the land below the horizon
        }
        *p *= scale;
    }
    let brightest = sun_color.max_element().max(1e-6);
    SkyLight {
        sky: Sky {
            width,
            height,
            radiance: pixels.iter().map(|p| p.to_array()).collect(),
            lux: sky_lux,
        },
        sun: Sun {
            direction: -to_sun,
            color: sun_color / brightest,
            lux: luminance(sun_color) * SPACE_LUX / luminance(sun_color / brightest).max(1e-6),
        },
        to_sun,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sky(height_degrees: f32) -> SkyLight {
        let s =
            SkySettings { sun_height: height_degrees.to_radians(), sun_heading: 0.5, dust: 1.5 };
        clear_sky(s, 64)
    }

    #[test]
    fn noon_matches_measured_daylight() {
        let s = sky(60.0);
        assert!((70_000.0..125_000.0).contains(&s.sun.lux), "sun {}", s.sun.lux);
        assert!((7_000.0..25_000.0).contains(&s.sky.lux), "sky {}", s.sky.lux);
        let up = s.sky.radiance[10];
        assert!(up[2] > up[0] * 1.5, "the sky overhead is blue: {up:?}");
    }

    #[test]
    fn a_low_sun_is_warmer_and_weaker() {
        let (noon, evening) = (sky(60.0).sun, sky(6.0).sun);
        assert!(evening.lux < noon.lux * 0.7);
        assert!(evening.color.z < noon.color.z * 0.6, "{} {}", evening.color, noon.color);
    }

    #[test]
    fn level_ground_receives_exactly_one() {
        let s = sky(35.0).sky;
        let mut level = Vec3::ZERO;
        for y in 0..s.height / 2 {
            let v = (y as f32 + 0.5) / s.height as f32;
            let area = libm::sinf(v * PI) * (PI / s.height as f32) * (2.0 * PI / s.width as f32);
            for x in 0..s.width {
                level +=
                    Vec3::from(s.radiance[(y * s.width + x) as usize]) * libm::cosf(v * PI) * area;
            }
        }
        assert!((luminance(level) - 1.0).abs() < 1e-3, "{level}");
    }
}
