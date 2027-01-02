//! Sky light calculated from the sun's height: sunlight scattered by air
//! and haze (Rayleigh and Mie), with clouds in front. For day and golden hour.

use crate::clouds::{CloudSettings, Daylight};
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

/// How much of the air's dimming counts for light that is scattered again.
const AGAIN: f32 = 0.25;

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
    let (mut from_air, mut from_dust, mut again) = (Vec3::ZERO, Vec3::ZERO, Vec3::ZERO);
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
        // Light scattered more than once comes from everywhere and is not lost
        // on its way as quickly. It makes the horizon pale instead of yellow.
        let longer = left_over((air + sun_air) * AGAIN, (dust + sun_dust) * AGAIN, dust_amount);
        again += longer * (AIR_BLUE * here_air + Vec3::splat(dust_amount * here_dust));
    }
    let mu = view.dot(to_sun);
    let g = 0.76_f32;
    let air_phase = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
    let dust_phase = 3.0 / (8.0 * PI) * ((1.0 - g * g) * (1.0 + mu * mu))
        / ((2.0 + g * g) * libm::powf(1.0 + g * g - 2.0 * g * mu, 1.5));
    from_air * AIR_BLUE * air_phase
        + from_dust * dust_amount * dust_phase
        + again * 0.5 / (4.0 * PI)
}

fn luminance(c: Vec3) -> f32 {
    c.dot(Vec3::new(0.2126, 0.7152, 0.0722))
}

/// The sky in every direction, with clouds when they are asked for.
pub fn sky(settings: SkySettings, clouds: Option<CloudSettings>, width: u32) -> SkyLight {
    let height = width / 2;
    let sun_height = settings.sun_height.clamp(0.02, PI / 2.0);
    let c = libm::cosf(sun_height);
    let to_sun = Vec3::new(
        libm::sinf(settings.sun_heading) * c,
        libm::sinf(sun_height),
        libm::cosf(settings.sun_heading) * c,
    );
    let dust = settings.dust.clamp(0.1, 10.0) * 4.0e-6;
    // The lowest 2 degrees are held, where a flat-earth step count is too coarse.
    let clear = |d: Vec3| radiance(Vec3::new(d.x, d.y.max(0.035), d.z).normalize(), to_sun, dust);
    let mut pixels = Vec::with_capacity((width * height) as usize);
    for i in 0..width * height {
        let (x, y) = (i % width, i / width);
        let d = Sky::direction((x as f32 + 0.5) / width as f32, (y as f32 + 0.5) / height as f32);
        pixels.push(if d.y > 0.0 { clear(d).to_array() } else { [0.0; 3] });
    }
    let level = level_light(&pixels, width);
    let (air, haze) = depth_to(Vec3::new(0.0, EARTH + 50.0, 0.0), to_sun, 24);
    let sun_color = left_over(air, haze, dust);
    // Light reflected by the land below the horizon.
    let ground = (level + sun_color * to_sun.y) * 0.18 / PI;
    pixels[(width * height / 2) as usize..].fill(ground.to_array());

    // Looked up, because calculating it for every cloud would take seconds.
    let behind = |d: Vec3| {
        let (x, y) = Sky::place(d);
        let (x, y) = ((x * width as f32) as u32 % width, (y * height as f32) as u32);
        Vec3::from(pixels[(y.min(height / 2 - 1) * width + x) as usize])
    };
    let light = Daylight { to_sun, sun_color, sky: level / PI, ground, behind: &behind };
    let clouds = clouds.map(|c| crate::clouds::clouds(c, &light));
    let mut sky = Sky { width, height, radiance: pixels, clouds, lux: 0.0 };
    let all = luminance(level_light(&sky.with_clouds(), width)).max(1e-12);
    let clouds = sky.clouds.iter_mut().flat_map(|c| &mut c.pixels);
    let colors = clouds.flat_map(|[r, g, b, _]| [r, g, b]);
    sky.radiance.iter_mut().flatten().chain(colors).for_each(|v| *v /= all);
    sky.lux = all * SPACE_LUX;

    let brightest = sun_color.max_element().max(1e-6);
    SkyLight {
        sky,
        sun: Sun {
            direction: -to_sun,
            color: sun_color / brightest,
            lux: luminance(sun_color) * SPACE_LUX / luminance(sun_color / brightest).max(1e-6),
        },
        to_sun,
    }
}

/// Light that the upper half of a sky picture throws on level ground.
fn level_light(pixels: &[[f32; 3]], width: u32) -> Vec3 {
    let height = width / 2;
    let mut level = Vec3::ZERO;
    for (y, row) in pixels.chunks_exact(width as usize).take(height as usize / 2).enumerate() {
        let down = (y as f32 + 0.5) / height as f32 * PI;
        let area = libm::sinf(down) * (PI / height as f32) * (2.0 * PI / width as f32);
        level += row.iter().map(|p| Vec3::from(*p)).sum::<Vec3>() * libm::cosf(down) * area;
    }
    level
}

#[cfg(test)]
mod tests {
    use super::*;

    fn clear(height_degrees: f32) -> SkyLight {
        let s =
            SkySettings { sun_height: height_degrees.to_radians(), sun_heading: 0.5, dust: 1.5 };
        sky(s, None, 64)
    }

    #[test]
    fn noon_matches_measured_daylight() {
        let s = clear(60.0);
        assert!((70_000.0..125_000.0).contains(&s.sun.lux), "sun {}", s.sun.lux);
        assert!((7_000.0..25_000.0).contains(&s.sky.lux), "sky {}", s.sky.lux);
        let up = s.sky.radiance[10];
        assert!(up[2] > up[0] * 1.5, "the sky overhead is blue: {up:?}");
    }

    #[test]
    fn a_low_sun_is_warmer_and_weaker() {
        let (noon, evening) = (clear(60.0).sun, clear(6.0).sun);
        assert!(evening.lux < noon.lux * 0.7);
        assert!(evening.color.z < noon.color.z * 0.6, "{} {}", evening.color, noon.color);
    }

    #[test]
    fn level_ground_receives_exactly_one_also_below_clouds() {
        let settings = SkySettings { sun_height: 0.6, sun_heading: 0.5, dust: 1.5 };
        let fair = CloudSettings { width: 192, ..CloudSettings::fair(3) };
        let lux = [None, Some(fair)].map(|clouds| {
            let s = sky(settings, clouds, 64).sky;
            let level = level_light(&s.with_clouds(), 64);
            assert!((luminance(level) - 1.0).abs() < 1e-3, "{level}");
            s.lux
        });
        assert!(lux[1] > lux[0], "white clouds add light: {lux:?}");
    }
}
