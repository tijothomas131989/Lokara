//! Pure-Rust seamless procedural PBR texture generator and zero-dependency PNG encoder.
//!
//! Produces tileable RGB/RGBA `image/png` byte buffers embedded directly inside `.glb`
//! files (`baseColorTexture`, `normalTexture`, `metallicRoughnessTexture`) so Google
//! Filament 1.82.0 renders crisp surface micro-detail, furrowed bark, stratified rock,
//! rippling ocean waves, and mottled botanical foliage instead of smooth untextured clay.

/// Encodes an 8-bit RGB image (`width * height * 3` bytes) into a valid PNG byte buffer
/// using uncompressed stored DEFLATE blocks (zero external crate dependencies, instant on mobile).
pub fn encode_png_rgb(width: u32, height: u32, rgb: &[u8]) -> Vec<u8> {
    let expected = (width as usize) * (height as usize) * 3;
    debug_assert_eq!(rgb.len(), expected);
    encode_png_inner(width, height, 2, 3, rgb) // color_type 2 = Truecolor RGB
}

fn encode_png_inner(width: u32, height: u32, color_type: u8, bpp: usize, pixels: &[u8]) -> Vec<u8> {
    let row_bytes = (width as usize) * bpp;
    let mut raw = Vec::with_capacity((row_bytes + 1) * (height as usize));
    for y in 0..height as usize {
        raw.push(0); // filter type 0 (None)
        let start = y * row_bytes;
        raw.extend_from_slice(&pixels[start..start + row_bytes]);
    }

    // Wrap raw scanlines in zlib header + stored DEFLATE blocks + Adler-32 trailer.
    let mut zlib = Vec::with_capacity(raw.len() + 64);
    zlib.push(0x78); // CMF: deflate, 32K window
    zlib.push(0x01); // FLG: no preset dict, fastest/check bits (0x7801 % 31 == 0)

    let mut offset = 0usize;
    while offset < raw.len() {
        let chunk_len = (raw.len() - offset).min(65535);
        let is_final = offset + chunk_len >= raw.len();
        zlib.push(if is_final { 0x01 } else { 0x00 });
        let len_le = (chunk_len as u16).to_le_bytes();
        let nlen_le = (!(chunk_len as u16)).to_le_bytes();
        zlib.extend_from_slice(&len_le);
        zlib.extend_from_slice(&nlen_le);
        zlib.extend_from_slice(&raw[offset..offset + chunk_len]);
        offset += chunk_len;
    }
    zlib.extend_from_slice(&adler32(&raw).to_be_bytes());

    let mut out = Vec::with_capacity(8 + 25 + zlib.len() + 24);
    out.extend_from_slice(&[137, 80, 78, 71, 13, 10, 26, 10]); // PNG signature

    let mut ihdr = [0u8; 13];
    ihdr[0..4].copy_from_slice(&width.to_be_bytes());
    ihdr[4..8].copy_from_slice(&height.to_be_bytes());
    ihdr[8] = 8; // bit depth
    ihdr[9] = color_type;
    ihdr[10] = 0; // compression
    ihdr[11] = 0; // filter
    ihdr[12] = 0; // interlace
    write_chunk(&mut out, b"IHDR", &ihdr);
    write_chunk(&mut out, b"IDAT", &zlib);
    write_chunk(&mut out, b"IEND", &[]);
    out
}

fn write_chunk(out: &mut Vec<u8>, tag: &[u8; 4], data: &[u8]) {
    out.extend_from_slice(&(data.len() as u32).to_be_bytes());
    let crc_start = out.len();
    out.extend_from_slice(tag);
    out.extend_from_slice(data);
    let crc = crc32(&out[crc_start..]);
    out.extend_from_slice(&crc.to_be_bytes());
}

fn crc32(bytes: &[u8]) -> u32 {
    let mut crc = 0xFFFF_FFFFu32;
    for &b in bytes {
        crc ^= b as u32;
        for _ in 0..8 {
            let mask = (crc & 1).wrapping_neg();
            crc = (crc >> 1) ^ (0xEDB8_8320u32 & mask);
        }
    }
    !crc
}

fn adler32(bytes: &[u8]) -> u32 {
    const MOD: u32 = 65521;
    let mut a = 1u32;
    let mut b = 0u32;
    for &x in bytes {
        a = (a + x as u32) % MOD;
        b = (b + a) % MOD;
    }
    (b << 16) | a
}

// Fast deterministic periodic value noise for perfectly seamless tiling textures.
fn hash2i(ix: i32, iy: i32, period: i32, seed: u32) -> f32 {
    let x = ix.rem_euclid(period) as u32;
    let y = iy.rem_euclid(period) as u32;
    let mut h = x.wrapping_mul(374_761_393)
        ^ y.wrapping_mul(668_265_263)
        ^ seed.wrapping_mul(2_246_822_519);
    h = (h ^ (h >> 13)).wrapping_mul(1_274_126_177);
    h ^= h >> 16;
    (h & 0x00FF_FFFF) as f32 / 16_777_215.0
}

fn tile_noise(u: f32, v: f32, period: i32, seed: u32) -> f32 {
    let fx = u * period as f32;
    let fy = v * period as f32;
    let ix = fx.floor() as i32;
    let iy = fy.floor() as i32;
    let tx = fx - ix as f32;
    let ty = fy - iy as f32;
    let sx = tx * tx * (3.0 - 2.0 * tx);
    let sy = ty * ty * (3.0 - 2.0 * ty);
    let n00 = hash2i(ix, iy, period, seed);
    let n10 = hash2i(ix + 1, iy, period, seed);
    let n01 = hash2i(ix, iy + 1, period, seed);
    let n11 = hash2i(ix + 1, iy + 1, period, seed);
    let nx0 = n00 + (n10 - n00) * sx;
    let nx1 = n01 + (n11 - n01) * sx;
    nx0 + (nx1 - nx0) * sy
}

fn tile_fbm(u: f32, v: f32, base_period: i32, octaves: u32, seed: u32) -> f32 {
    let mut sum = 0.0f32;
    let mut amp = 0.5f32;
    let mut norm = 0.0f32;
    let mut period = base_period;
    for i in 0..octaves {
        sum += tile_noise(u, v, period, seed.wrapping_add(i.wrapping_mul(131))) * amp;
        norm += amp;
        amp *= 0.5;
        period *= 2;
    }
    if norm > 0.0 {
        sum / norm
    } else {
        0.5
    }
}

fn height_to_normal_png(size: u32, heights: &[f32], strength: f32) -> Vec<u8> {
    let s = size as usize;
    let mut rgb = vec![0u8; s * s * 3];
    for y in 0..s {
        let ym = (y + s - 1) % s;
        let yp = (y + 1) % s;
        for x in 0..s {
            let xm = (x + s - 1) % s;
            let xp = (x + 1) % s;
            let hl = heights[y * s + xm];
            let hr = heights[y * s + xp];
            let hu = heights[ym * s + x];
            let hd = heights[yp * s + x];
            let dx = (hl - hr) * strength;
            let dy = (hu - hd) * strength;
            let dz = 1.0f32;
            let len = (dx * dx + dy * dy + dz * dz).sqrt().max(1e-5);
            let i = (y * s + x) * 3;
            rgb[i] = (((dx / len) * 0.5 + 0.5).clamp(0.0, 1.0) * 255.0) as u8;
            rgb[i + 1] = (((dy / len) * 0.5 + 0.5).clamp(0.0, 1.0) * 255.0) as u8;
            rgb[i + 2] = (((dz / len) * 0.5 + 0.5).clamp(0.0, 1.0) * 255.0) as u8;
        }
    }
    encode_png_rgb(size, size, &rgb)
}

fn to_u8(v: f32) -> u8 {
    (v.clamp(0.0, 1.0) * 255.0) as u8
}

/// Complete embedded procedural PBR texture suite packed into every `.glb` world.
pub struct WorldPbrTextures {
    pub terrain_albedo: Vec<u8>,
    pub terrain_normal: Vec<u8>,
    pub terrain_mr: Vec<u8>,
    pub water_normal: Vec<u8>,
    pub rock_albedo: Vec<u8>,
    pub rock_normal: Vec<u8>,
    pub bark_albedo: Vec<u8>,
    pub bark_normal: Vec<u8>,
    pub foliage_albedo: Vec<u8>,
    pub foliage_normal: Vec<u8>,
}

pub fn generate_world_pbr_textures(size: u32, seed: u64) -> WorldPbrTextures {
    let s = size as usize;
    let base_seed = (seed & 0xFFFF_FFFF) as u32;
    let inv = 1.0 / size as f32;
    let tau = std::f32::consts::TAU;

    // 1. Terrain micro-detail (neutral high-value luminance so vertex COLOR_0 drives macro biome).
    let mut t_h = vec![0.0f32; s * s];
    let mut t_rgb = vec![0u8; s * s * 3];
    let mut t_mr = vec![0u8; s * s * 3];
    for y in 0..s {
        let v = y as f32 * inv;
        for x in 0..s {
            let u = x as f32 * inv;
            let macro_n = tile_fbm(u, v, 6, 4, base_seed ^ 0x11);
            let grit = tile_fbm(u, v, 24, 3, base_seed ^ 0x29);
            let fine = tile_noise(u, v, 64, base_seed ^ 0x47);
            let ripple = ((u * 8.0 + v * 2.0 + macro_n * 1.4) * tau).sin() * 0.5 + 0.5;
            let h = macro_n * 0.50 + grit * 0.30 + ripple * 0.10 + fine * 0.10;
            t_h[y * s + x] = h;
            let lum = 0.64 + h * 0.36;
            let i = (y * s + x) * 3;
            t_rgb[i] = to_u8(lum * (0.98 + (fine - 0.5) * 0.08));
            t_rgb[i + 1] = to_u8(lum * (0.98 + (grit - 0.5) * 0.06));
            t_rgb[i + 2] = to_u8(lum * (0.94 + (macro_n - 0.5) * 0.08));
            // glTF metallicRoughness: R=AO(1), G=roughness, B=metallic
            let rough = (0.76 + (1.0 - h) * 0.22).clamp(0.62, 0.98);
            t_mr[i] = 255;
            t_mr[i + 1] = to_u8(rough);
            t_mr[i + 2] = to_u8(0.02);
        }
    }
    let terrain_albedo = encode_png_rgb(size, size, &t_rgb);
    let terrain_normal = height_to_normal_png(size, &t_h, 5.5);
    let terrain_mr = encode_png_rgb(size, size, &t_mr);

    // 2. Water capillary & swell wave normal map (tileable layered sine waves + micro ripples).
    let mut w_h = vec![0.0f32; s * s];
    for y in 0..s {
        let v = y as f32 * inv;
        for x in 0..s {
            let u = x as f32 * inv;
            let swell1 = ((u * 2.0 + v * 1.0) * tau).sin() * 0.32;
            let swell2 = ((u * -3.0 + v * 4.0) * tau + 0.9).sin() * 0.22;
            let chop1 = ((u * 7.0 + v * -5.0) * tau + 1.7).sin() * 0.12;
            let chop2 = ((u * -11.0 + v * 9.0) * tau + 2.4).sin() * 0.07;
            let micro = tile_fbm(u, v, 16, 3, base_seed ^ 0x83) * 0.28;
            w_h[y * s + x] = 0.5 + swell1 + swell2 + chop1 + chop2 + (micro - 0.14);
        }
    }
    let water_normal = height_to_normal_png(size, &w_h, 4.2);

    // 3. Stratified granite/basalt rock albedo + sharp fractured normal map.
    let mut r_h = vec![0.0f32; s * s];
    let mut r_rgb = vec![0u8; s * s * 3];
    for y in 0..s {
        let v = y as f32 * inv;
        for x in 0..s {
            let u = x as f32 * inv;
            let fbm = tile_fbm(u, v, 5, 4, base_seed ^ 0xA1);
            let strata = (((v * 7.0 + fbm * 1.6) * tau).sin() * 0.5 + 0.5).powf(0.7);
            let crack_raw = (tile_noise(u, v, 12, base_seed ^ 0xB5) - 0.5).abs() * 2.0;
            let crack = crack_raw.powf(0.35);
            let grain = tile_noise(u, v, 48, base_seed ^ 0xC9);
            let h = (strata * 0.42 + fbm * 0.34 + grain * 0.24) * (0.55 + 0.45 * crack);
            r_h[y * s + x] = h;
            let lichen = ((tile_fbm(u, v, 8, 3, base_seed ^ 0xD1) - 0.62) * 3.0).clamp(0.0, 1.0);
            let shade = 0.42 + h * 0.56;
            let i = (y * s + x) * 3;
            let r = shade * (1.0 - lichen * 0.22) + lichen * 0.10;
            let g = shade * 0.99 + lichen * 0.18;
            let b = shade * 0.94 - lichen * 0.08;
            r_rgb[i] = to_u8(r);
            r_rgb[i + 1] = to_u8(g);
            r_rgb[i + 2] = to_u8(b);
        }
    }
    let rock_albedo = encode_png_rgb(size, size, &r_rgb);
    let rock_normal = height_to_normal_png(size, &r_h, 7.5);

    // 4. Furrowed tree bark albedo + deep vertical ridge normal map.
    let mut b_h = vec![0.0f32; s * s];
    let mut b_rgb = vec![0u8; s * s * 3];
    for y in 0..s {
        let v = y as f32 * inv;
        for x in 0..s {
            let u = x as f32 * inv;
            let warp = tile_fbm(u, v, 6, 3, base_seed ^ 0xE2);
            let ridge = ((u * 14.0 + warp * 0.9) * tau).sin() * 0.5 + 0.5;
            let fibers = tile_noise(u, v, 32, base_seed ^ 0xF3);
            let h = ridge.powf(0.65) * 0.68 + fibers * 0.22 + warp * 0.10;
            b_h[y * s + x] = h;
            let i = (y * s + x) * 3;
            b_rgb[i] = to_u8(0.32 + h * 0.46);
            b_rgb[i + 1] = to_u8(0.24 + h * 0.34);
            b_rgb[i + 2] = to_u8(0.18 + h * 0.25);
        }
    }
    let bark_albedo = encode_png_rgb(size, size, &b_rgb);
    let bark_normal = height_to_normal_png(size, &b_h, 8.0);

    // 5. Dense mottled botanical leaf-cluster foliage texture (rich natural shadow pockets).
    let mut f_h = vec![0.0f32; s * s];
    let mut f_rgb = vec![0u8; s * s * 3];
    for y in 0..s {
        let v = y as f32 * inv;
        for x in 0..s {
            let u = x as f32 * inv;
            let clump = tile_fbm(u, v, 8, 3, base_seed ^ 0x123);
            let leaves = tile_fbm(u, v, 24, 3, base_seed ^ 0x456);
            let speck = tile_noise(u, v, 64, base_seed ^ 0x789);
            let h = clump * 0.38 + leaves * 0.42 + speck * 0.20;
            f_h[y * s + x] = h;
            // High-contrast dark interior cavities vs sunlit leaf tips kill the "green sphere" look.
            let lit = ((h - 0.28) * 1.45).clamp(0.18, 1.0);
            let i = (y * s + x) * 3;
            f_rgb[i] = to_u8(lit * (0.64 + speck * 0.22));
            f_rgb[i + 1] = to_u8(lit * (0.94 + leaves * 0.08));
            f_rgb[i + 2] = to_u8(lit * (0.50 + clump * 0.16));
        }
    }
    let foliage_albedo = encode_png_rgb(size, size, &f_rgb);
    let foliage_normal = height_to_normal_png(size, &f_h, 7.0);

    WorldPbrTextures {
        terrain_albedo,
        terrain_normal,
        terrain_mr,
        water_normal,
        rock_albedo,
        rock_normal,
        bark_albedo,
        bark_normal,
        foliage_albedo,
        foliage_normal,
    }
}
