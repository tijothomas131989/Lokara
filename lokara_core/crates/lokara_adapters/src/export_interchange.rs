//! Scene Interchange (glTF 2.0 for Google Filament `gltfio`),
//! 3D Print 3MF XML Model Export (`EXPT-001` gated), and Still-Image Export (Phase 15.3 & 17.3).

use crate::atomic_write_with_snapshot;
use lokara_app::AppError;
use lokara_domain::geometry::{MeshBuffer, PrintValidationReport};
use lokara_engine::{EvaluatedCameraFrame, SceneGraph};
use serde::{Deserialize, Serialize};
use std::path::Path;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct StillRenderMetadata {
    pub project_id: String,
    pub seed: u64,
    pub width: u32,
    pub height: u32,
    pub time_s: f32,
    pub camera_position: [f32; 3],
    pub camera_target: [f32; 3],
    pub fov_deg: f32,
}

/// Exports a `SceneGraph` to a self-contained embedded glTF 2.0 JSON file
/// matching ADR-0001 (`+Y` Up, `-Z` Forward, metres) for Google Filament `gltfio`.
pub fn export_scene_gltf(scene: &SceneGraph, target_path: &Path) -> Result<(), AppError> {
    let mut bin_bytes: Vec<u8> = Vec::new();
    let mut buffer_views = Vec::new();
    let mut accessors = Vec::new();
    let mut meshes = Vec::new();
    let mut nodes = Vec::new();
    let mut root_node_indices = Vec::new();

    for (idx, node) in scene.nodes.iter().enumerate() {
        if node.mesh.vertices.is_empty() || node.mesh.indices.is_empty() {
            continue;
        }
        // Align buffer offset to 4 bytes
        while !bin_bytes.len().is_multiple_of(4) {
            bin_bytes.push(0);
        }
        let pos_offset = bin_bytes.len();
        let mut min_p = [f32::INFINITY; 3];
        let mut max_p = [f32::NEG_INFINITY; 3];

        for v in &node.mesh.vertices {
            for axis in 0..3 {
                min_p[axis] = min_p[axis].min(v.position[axis]);
                max_p[axis] = max_p[axis].max(v.position[axis]);
                bin_bytes.extend_from_slice(&v.position[axis].to_le_bytes());
            }
        }
        let pos_len = bin_bytes.len() - pos_offset;

        let idx_offset = bin_bytes.len();
        for &index in &node.mesh.indices {
            bin_bytes.extend_from_slice(&index.to_le_bytes());
        }
        let idx_len = bin_bytes.len() - idx_offset;

        let pos_view_idx = buffer_views.len();
        buffer_views.push(serde_json::json!({
            "buffer": 0,
            "byteOffset": pos_offset,
            "byteLength": pos_len,
            "target": 34962
        }));

        let idx_view_idx = buffer_views.len();
        buffer_views.push(serde_json::json!({
            "buffer": 0,
            "byteOffset": idx_offset,
            "byteLength": idx_len,
            "target": 34963
        }));

        let pos_acc_idx = accessors.len();
        accessors.push(serde_json::json!({
            "bufferView": pos_view_idx,
            "componentType": 5126,
            "count": node.mesh.vertices.len(),
            "type": "VEC3",
            "min": min_p,
            "max": max_p
        }));

        let idx_acc_idx = accessors.len();
        accessors.push(serde_json::json!({
            "bufferView": idx_view_idx,
            "componentType": 5125,
            "count": node.mesh.indices.len(),
            "type": "SCALAR"
        }));

        let mesh_idx = meshes.len();
        meshes.push(serde_json::json!({
            "name": node.name,
            "primitives": [{
                "attributes": { "POSITION": pos_acc_idx },
                "indices": idx_acc_idx
            }]
        }));

        root_node_indices.push(nodes.len());
        nodes.push(serde_json::json!({
            "name": format!("{}_{idx}", node.object_id),
            "mesh": mesh_idx,
            "translation": node.transform.position,
            "rotation": node.transform.rotation_xyzw,
            "scale": node.transform.scale
        }));
    }

    let b64 = encode_base64(&bin_bytes);
    let gltf = serde_json::json!({
        "asset": {
            "version": "2.0",
            "generator": "LOKARA Procedural Engine"
        },
        "scene": 0,
        "scenes": [{ "nodes": root_node_indices }],
        "nodes": nodes,
        "meshes": meshes,
        "buffers": [{
            "uri": format!("data:application/octet-stream;base64,{b64}"),
            "byteLength": bin_bytes.len()
        }],
        "bufferViews": buffer_views,
        "accessors": accessors
    });

    let bytes = serde_json::to_vec_pretty(&gltf).map_err(|e| AppError::Project(e.to_string()))?;
    atomic_write_with_snapshot(target_path, None, &bytes)?;
    Ok(())
}

/// Generates a 3MF `3dmodel.model` XML document strictly gated by `validate_for_print()` (`EXPT-001`).
pub fn export_3mf_model_xml(
    mesh: &MeshBuffer,
    target_path: &Path,
    scale_m_to_mm: f32,
) -> Result<PrintValidationReport, AppError> {
    let report = mesh.validate_for_print();
    if !report.printable {
        return Err(AppError::Project(format!(
            "3MF print export blocked: {}",
            report.warnings.join(" ")
        )));
    }

    let scale = scale_m_to_mm.max(0.01);
    let mut xml = String::new();
    xml.push_str("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n");
    xml.push_str("<model unit=\"millimeter\" xml:lang=\"en-US\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">\n");
    xml.push_str(
        "  <resources>\n    <object id=\"1\" type=\"model\">\n      <mesh>\n        <vertices>\n",
    );

    for v in &mesh.vertices {
        let x = v.position[0] * scale;
        let y = -v.position[2] * scale;
        let z = v.position[1] * scale;
        xml.push_str(&format!(
            "          <vertex x=\"{x:.4}\" y=\"{y:.4}\" z=\"{z:.4}\" />\n"
        ));
    }
    xml.push_str("        </vertices>\n        <triangles>\n");
    for &[a, b, c] in mesh.indices.as_chunks::<3>().0 {
        xml.push_str(&format!(
            "          <triangle v1=\"{a}\" v2=\"{b}\" v3=\"{c}\" />\n"
        ));
    }
    xml.push_str("        </triangles>\n      </mesh>\n    </object>\n  </resources>\n");
    xml.push_str("  <build>\n    <item objectid=\"1\" />\n  </build>\n</model>\n");

    atomic_write_with_snapshot(target_path, None, xml.as_bytes())?;
    Ok(report)
}

/// Renders a deterministic PPM still preview frame + reproducibility JSON sidecar (Phase 15.3).
pub fn export_still_preview_and_metadata(
    scene: &SceneGraph,
    camera: EvaluatedCameraFrame,
    width: u32,
    height: u32,
    time_s: f32,
    ppm_path: &Path,
    metadata_path: &Path,
) -> Result<StillRenderMetadata, AppError> {
    let w = width.clamp(32, 1920);
    let h = height.clamp(32, 1080);

    let mut ppm = format!("P6\n{w} {h}\n255\n").into_bytes();
    ppm.reserve((w * h * 3) as usize);

    // Deterministic atmospheric sky + valley gradient baseline frame
    let pitch_bias = ((camera.target[1] - camera.position[1]) * 0.04).clamp(-0.3, 0.3);
    for py in 0..h {
        let ny = 1.0 - (py as f32 / h as f32);
        let horizon = (ny + pitch_bias).clamp(0.0, 1.0);
        for px in 0..w {
            let nx = px as f32 / w as f32;
            let (r, g, b) = if horizon > 0.48 {
                let sky_t = ((horizon - 0.48) / 0.52).clamp(0.0, 1.0);
                (
                    (110.0 - 75.0 * sky_t) as u8,
                    (175.0 - 75.0 * sky_t) as u8,
                    (235.0 - 30.0 * sky_t) as u8,
                )
            } else {
                let terrain_t = (horizon / 0.48).clamp(0.0, 1.0);
                let valley_wave = ((nx * 6.0).sin() * 0.5 + 0.5) * 22.0;
                (
                    (32.0 + 35.0 * terrain_t) as u8,
                    (78.0 + 55.0 * terrain_t + valley_wave) as u8,
                    (46.0 + 30.0 * terrain_t) as u8,
                )
            };
            ppm.push(r);
            ppm.push(g);
            ppm.push(b);
        }
    }

    atomic_write_with_snapshot(ppm_path, None, &ppm)?;

    let meta = StillRenderMetadata {
        project_id: scene.project_id.clone(),
        seed: scene.seed,
        width: w,
        height: h,
        time_s,
        camera_position: camera.position,
        camera_target: camera.target,
        fov_deg: camera.fov_deg,
    };
    let meta_bytes =
        serde_json::to_vec_pretty(&meta).map_err(|e| AppError::Project(e.to_string()))?;
    atomic_write_with_snapshot(metadata_path, None, &meta_bytes)?;
    Ok(meta)
}

fn encode_base64(input: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(input.len().div_ceil(3) * 4);
    for chunk in input.chunks(3) {
        let b0 = chunk[0] as u32;
        let b1 = if chunk.len() > 1 { chunk[1] as u32 } else { 0 };
        let b2 = if chunk.len() > 2 { chunk[2] as u32 } else { 0 };
        let triple = (b0 << 16) | (b1 << 8) | b2;
        out.push(TABLE[((triple >> 18) & 0x3F) as usize] as char);
        out.push(TABLE[((triple >> 12) & 0x3F) as usize] as char);
        out.push(if chunk.len() > 1 {
            TABLE[((triple >> 6) & 0x3F) as usize] as char
        } else {
            '='
        });
        out.push(if chunk.len() > 2 {
            TABLE[(triple & 0x3F) as usize] as char
        } else {
            '='
        });
    }
    out
}
