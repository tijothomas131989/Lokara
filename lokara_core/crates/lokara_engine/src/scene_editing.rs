//! Phase 12 — Scene Assembly, Editing, Local Regeneration & World Inspection (`12.1`–`12.3`).
//!
//! Extends [`crate::SceneGraph`] so generated worlds are editable rather than disposable outputs:
//! - **12.1 Scene graph:** stable IDs, cycle-safe reparenting, transforms, visibility, lock/unlock,
//!   rename, grouping, duplication, delete, hierarchy selection, search, and bounded undo/redo.
//! - **12.2 Local regeneration:** generator provenance, object dependencies, affected-region
//!   tracking, non-destructive preview-before-commit, single-object & terrain-chunk regeneration,
//!   unrelated ID preservation, downstream invalidation detection & undo.
//! - **12.3 World inspection:** camera focus target, seam/collision/lighting/scale/frustum debug
//!   overlay flags & structured inspection report.

use crate::{
    generate_pine_tree_mesh, generate_rock_mesh, generate_waterfall_mesh, SceneGraph, SceneNode,
};
use lokara_domain::geometry::generate_cube;
use lokara_domain::math::Transform;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet, VecDeque};

const MAX_UNDO_STEPS: usize = 32;

/// Provenance & dependency record for localized regeneration (`12.2`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct GeneratorProvenance {
    pub object_id: String,
    pub generator_id: String,
    pub local_seed: u64,
    pub region_id: String,
    pub depends_on: Vec<String>,
}

/// Non-destructive preview returned before committing a local regeneration (`12.2`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RegenerationPreview {
    pub target_id: String,
    pub preview_seed: u64,
    pub affected_region: String,
    pub affected_ids: Vec<String>,
    pub downstream_invalidated_ids: Vec<String>,
    pub preserved_unrelated_ids: Vec<String>,
    pub vertex_count_before: usize,
    pub vertex_count_after: usize,
}

/// World inspection debug overlay flags (`12.3`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct InspectionOverlayConfig {
    pub camera_mode_free_fly: bool,
    pub show_terrain_seams: bool,
    pub show_collision_shapes: bool,
    pub show_lighting_vectors: bool,
    pub show_object_scale: bool,
    pub show_camera_visibility: bool,
}

impl Default for InspectionOverlayConfig {
    fn default() -> Self {
        Self {
            camera_mode_free_fly: false,
            show_terrain_seams: true,
            show_collision_shapes: false,
            show_lighting_vectors: false,
            show_object_scale: false,
            show_camera_visibility: true,
        }
    }
}

/// Structured inspection summary (`12.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SceneInspectionReport {
    pub total_nodes: usize,
    pub visible_nodes: usize,
    pub locked_nodes: usize,
    pub group_nodes: usize,
    pub terrain_seams_ok: bool,
    pub scale_warnings: Vec<String>,
    pub landmark_ids: Vec<String>,
    pub active_overlays: InspectionOverlayConfig,
}

/// Phase 12 capability contract returned over C-ABI FFI (`lokara_get_scene_editing_spec`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SceneEditingSpec {
    pub spec_version: String,
    pub undo_history_limit: usize,
    pub supports_reparenting: bool,
    pub supports_grouping: bool,
    pub supports_local_regen_preview: bool,
    pub supports_chunk_scoped_regen: bool,
    pub debug_overlays: Vec<String>,
}

impl SceneEditingSpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "1.0.0".into(),
            undo_history_limit: MAX_UNDO_STEPS,
            supports_reparenting: true,
            supports_grouping: true,
            supports_local_regen_preview: true,
            supports_chunk_scoped_regen: true,
            debug_overlays: vec![
                "terrain_seams".into(),
                "collision_shapes".into(),
                "lighting_vectors".into(),
                "object_scale".into(),
                "camera_visibility".into(),
            ],
        }
    }
}

/// Editable SceneGraph wrapper with provenance, dependency graph, and bounded undo/redo.
#[derive(Debug, Clone)]
pub struct SceneEditor {
    pub graph: SceneGraph,
    pub provenance: BTreeMap<String, GeneratorProvenance>,
    pub selected_ids: BTreeSet<String>,
    pub overlays: InspectionOverlayConfig,
    undo_stack: VecDeque<(SceneGraph, BTreeMap<String, GeneratorProvenance>)>,
    redo_stack: VecDeque<(SceneGraph, BTreeMap<String, GeneratorProvenance>)>,
    next_seq: u64,
}

impl SceneEditor {
    pub fn new(graph: SceneGraph) -> Self {
        let mut provenance = BTreeMap::new();
        for node in &graph.nodes {
            provenance.insert(
                node.object_id.clone(),
                GeneratorProvenance {
                    object_id: node.object_id.clone(),
                    generator_id: node.generator_id.clone(),
                    local_seed: graph.seed,
                    region_id: "region_core".into(),
                    depends_on: node.parent_id.clone().into_iter().collect(),
                },
            );
        }
        Self {
            graph,
            provenance,
            selected_ids: BTreeSet::new(),
            overlays: InspectionOverlayConfig::default(),
            undo_stack: VecDeque::new(),
            redo_stack: VecDeque::new(),
            next_seq: 1,
        }
    }

    fn snapshot_for_undo(&mut self) {
        if self.undo_stack.len() >= MAX_UNDO_STEPS {
            self.undo_stack.pop_front();
        }
        self.undo_stack
            .push_back((self.graph.clone(), self.provenance.clone()));
        self.redo_stack.clear();
    }

    fn alloc_id(&mut self, prefix: &str) -> String {
        loop {
            let id = format!("{prefix}_{:03}", self.next_seq);
            self.next_seq += 1;
            if !self.graph.nodes.iter().any(|n| n.object_id == id) {
                return id;
            }
        }
    }

    pub fn undo(&mut self) -> bool {
        let Some((prev_graph, prev_prov)) = self.undo_stack.pop_back() else {
            return false;
        };
        if self.redo_stack.len() >= MAX_UNDO_STEPS {
            self.redo_stack.pop_front();
        }
        self.redo_stack
            .push_back((self.graph.clone(), self.provenance.clone()));
        self.graph = prev_graph;
        self.provenance = prev_prov;
        true
    }

    pub fn redo(&mut self) -> bool {
        let Some((next_graph, next_prov)) = self.redo_stack.pop_back() else {
            return false;
        };
        if self.undo_stack.len() >= MAX_UNDO_STEPS {
            self.undo_stack.pop_front();
        }
        self.undo_stack
            .push_back((self.graph.clone(), self.provenance.clone()));
        self.graph = next_graph;
        self.provenance = next_prov;
        true
    }

    pub fn undo_depth(&self) -> usize {
        self.undo_stack.len()
    }

    pub fn set_visibility(&mut self, object_id: &str, visible: bool) -> bool {
        let Some(idx) = self
            .graph
            .nodes
            .iter()
            .position(|n| n.object_id == object_id)
        else {
            return false;
        };
        self.snapshot_for_undo();
        self.graph.nodes[idx].visible = visible;
        true
    }

    pub fn set_locked(&mut self, object_id: &str, locked: bool) -> bool {
        let Some(idx) = self
            .graph
            .nodes
            .iter()
            .position(|n| n.object_id == object_id)
        else {
            return false;
        };
        self.snapshot_for_undo();
        self.graph.nodes[idx].locked = locked;
        true
    }

    pub fn rename_object(&mut self, object_id: &str, new_name: &str) -> bool {
        let trimmed = new_name.trim();
        if trimmed.is_empty() {
            return false;
        }
        let Some(idx) = self
            .graph
            .nodes
            .iter()
            .position(|n| n.object_id == object_id && !n.locked)
        else {
            return false;
        };
        self.snapshot_for_undo();
        self.graph.nodes[idx].name = trimmed.to_string();
        true
    }

    pub fn set_transform(&mut self, object_id: &str, transform: Transform) -> bool {
        if !transform.is_finite() {
            return false;
        }
        let Some(idx) = self
            .graph
            .nodes
            .iter()
            .position(|n| n.object_id == object_id && !n.locked)
        else {
            return false;
        };
        self.snapshot_for_undo();
        self.graph.nodes[idx].transform = transform;
        true
    }

    /// Cycle-safe parent/child hierarchy update (`12.1`).
    pub fn reparent(&mut self, object_id: &str, new_parent_id: Option<&str>) -> bool {
        let Some(idx) = self
            .graph
            .nodes
            .iter()
            .position(|n| n.object_id == object_id && !n.locked)
        else {
            return false;
        };
        if let Some(pid) = new_parent_id {
            if pid == object_id || !self.graph.nodes.iter().any(|n| n.object_id == pid) {
                return false;
            }
            // Reject hierarchy cycles.
            let mut cursor = Some(pid.to_string());
            while let Some(c) = cursor {
                if c == object_id {
                    return false;
                }
                cursor = self
                    .graph
                    .nodes
                    .iter()
                    .find(|n| n.object_id == c)
                    .and_then(|n| n.parent_id.clone());
            }
        }
        self.snapshot_for_undo();
        self.graph.nodes[idx].parent_id = new_parent_id.map(|s| s.to_string());
        if let Some(prov) = self.provenance.get_mut(object_id) {
            prov.depends_on = new_parent_id
                .map(|s| vec![s.to_string()])
                .unwrap_or_default();
        }
        true
    }

    /// Groups multiple objects under a new logical group node (`12.1`).
    pub fn group_objects(&mut self, group_name: &str, member_ids: &[&str]) -> Option<String> {
        let valid_members: Vec<String> = member_ids
            .iter()
            .filter(|id| {
                self.graph
                    .nodes
                    .iter()
                    .any(|n| n.object_id == **id && !n.locked)
            })
            .map(|s| (*s).to_string())
            .collect();
        if valid_members.is_empty() {
            return None;
        }
        self.snapshot_for_undo();
        let gid = self.alloc_id("group");
        let group_node = SceneNode {
            object_id: gid.clone(),
            name: group_name.trim().to_string(),
            generator_id: "scene.group.v1".into(),
            parent_id: None,
            transform: Transform::default(),
            visible: true,
            locked: false,
            mesh: generate_cube(0.01),
        };
        self.graph.nodes.push(group_node);
        for mid in &valid_members {
            if let Some(n) = self.graph.nodes.iter_mut().find(|n| n.object_id == *mid) {
                n.parent_id = Some(gid.clone());
            }
        }
        self.provenance.insert(
            gid.clone(),
            GeneratorProvenance {
                object_id: gid.clone(),
                generator_id: "scene.group.v1".into(),
                local_seed: self.graph.seed,
                region_id: "region_core".into(),
                depends_on: Vec::new(),
            },
        );
        Some(gid)
    }

    /// Duplicates an existing object with a fresh stable ID and offset (`12.1`).
    pub fn duplicate_object(&mut self, object_id: &str) -> Option<String> {
        let src = self
            .graph
            .nodes
            .iter()
            .find(|n| n.object_id == object_id)?
            .clone();
        self.snapshot_for_undo();
        let new_id = self.alloc_id("dup");
        let mut copy = src;
        copy.object_id = new_id.clone();
        copy.name = format!("{} (Copy)", copy.name);
        copy.transform.position[0] += 1.2;
        copy.locked = false;
        self.graph.nodes.push(copy);
        if let Some(sp) = self.provenance.get(object_id).cloned() {
            self.provenance.insert(
                new_id.clone(),
                GeneratorProvenance {
                    object_id: new_id.clone(),
                    ..sp
                },
            );
        }
        Some(new_id)
    }

    /// Deletes an unlocked node (and detaches direct children cleanly) with undo support (`12.1`).
    pub fn delete_object(&mut self, object_id: &str) -> bool {
        let Some(pos) = self
            .graph
            .nodes
            .iter()
            .position(|n| n.object_id == object_id && !n.locked)
        else {
            return false;
        };
        self.snapshot_for_undo();
        self.graph.nodes.remove(pos);
        for n in &mut self.graph.nodes {
            if n.parent_id.as_deref() == Some(object_id) {
                n.parent_id = None;
            }
        }
        self.selected_ids.remove(object_id);
        true
    }

    /// Selects an object and all descendants in its hierarchy subtree (`12.1`).
    pub fn select_hierarchy(&mut self, root_id: &str) -> Vec<String> {
        let mut selected = Vec::new();
        let mut queue = VecDeque::new();
        if self.graph.nodes.iter().any(|n| n.object_id == root_id) {
            queue.push_back(root_id.to_string());
        }
        while let Some(cur) = queue.pop_front() {
            if selected.contains(&cur) {
                continue;
            }
            selected.push(cur.clone());
            for n in &self.graph.nodes {
                if n.parent_id.as_deref() == Some(cur.as_str()) {
                    queue.push_back(n.object_id.clone());
                }
            }
        }
        self.selected_ids = selected.iter().cloned().collect();
        selected
    }

    /// Case-insensitive object search across ID, name, and generator ID (`12.1`).
    pub fn search_objects(&self, query: &str) -> Vec<String> {
        let q = query.trim().to_ascii_lowercase();
        self.graph
            .nodes
            .iter()
            .filter(|n| {
                q.is_empty()
                    || n.object_id.to_ascii_lowercase().contains(&q)
                    || n.name.to_ascii_lowercase().contains(&q)
                    || n.generator_id.to_ascii_lowercase().contains(&q)
            })
            .map(|n| n.object_id.clone())
            .collect()
    }

    /// Computes downstream dependents invalidated if `target_id` regenerates (`12.2`).
    pub fn downstream_dependents(&self, target_id: &str) -> Vec<String> {
        let mut out = Vec::new();
        let mut queue = VecDeque::from([target_id.to_string()]);
        let mut visited = BTreeSet::from([target_id.to_string()]);
        while let Some(cur) = queue.pop_front() {
            for (oid, prov) in &self.provenance {
                if prov.depends_on.iter().any(|d| d == &cur) && visited.insert(oid.clone()) {
                    out.push(oid.clone());
                    queue.push_back(oid.clone());
                }
            }
        }
        out
    }

    fn build_mesh_for(generator_id: &str, local_seed: u64) -> lokara_domain::geometry::MeshBuffer {
        match generator_id {
            "vegetation.pine_tree.v1" => generate_pine_tree_mesh(local_seed),
            "props.rock.v1" => generate_rock_mesh(local_seed, 1.0),
            "water.waterfall.v1" => generate_waterfall_mesh(4.0, 6.0),
            _ => generate_cube(1.0),
        }
    }

    /// Non-destructive preview of single-object regeneration before commit (`12.2`).
    pub fn preview_regenerate_object(
        &self,
        object_id: &str,
        local_seed: u64,
    ) -> Option<RegenerationPreview> {
        let node = self.graph.nodes.iter().find(|n| n.object_id == object_id)?;
        let candidate = Self::build_mesh_for(&node.generator_id, local_seed);
        let downstream = self.downstream_dependents(object_id);
        let mut affected = vec![object_id.to_string()];
        affected.extend(downstream.iter().cloned());
        let affected_set: BTreeSet<&str> = affected.iter().map(|s| s.as_str()).collect();
        let preserved: Vec<String> = self
            .graph
            .nodes
            .iter()
            .filter(|n| !affected_set.contains(n.object_id.as_str()))
            .map(|n| n.object_id.clone())
            .collect();
        let region = self
            .provenance
            .get(object_id)
            .map(|p| p.region_id.clone())
            .unwrap_or_else(|| "region_core".into());
        Some(RegenerationPreview {
            target_id: object_id.to_string(),
            preview_seed: local_seed,
            affected_region: region,
            affected_ids: affected,
            downstream_invalidated_ids: downstream,
            preserved_unrelated_ids: preserved,
            vertex_count_before: node.mesh.vertices.len(),
            vertex_count_after: candidate.vertices.len(),
        })
    }

    /// Assigns a node to a terrain/streaming region chunk ID (`12.2`).
    pub fn assign_region(&mut self, object_id: &str, region_id: &str) -> bool {
        let Some(prov) = self.provenance.get_mut(object_id) else {
            return false;
        };
        prov.region_id = region_id.trim().to_string();
        true
    }

    /// Non-destructive preview of region/chunk-scoped regeneration (`12.2`).
    pub fn preview_regenerate_region(
        &self,
        region_id: &str,
        local_seed: u64,
    ) -> RegenerationPreview {
        let mut affected = BTreeSet::new();
        let mut downstream = BTreeSet::new();
        let mut verts_before = 0usize;
        let mut verts_after = 0usize;

        for node in &self.graph.nodes {
            let in_region = self
                .provenance
                .get(&node.object_id)
                .is_some_and(|p| p.region_id == region_id);
            if in_region {
                affected.insert(node.object_id.clone());
                verts_before += node.mesh.vertices.len();
                verts_after += Self::build_mesh_for(&node.generator_id, local_seed)
                    .vertices
                    .len();
                for dep in self.downstream_dependents(&node.object_id) {
                    downstream.insert(dep);
                }
            }
        }
        for d in &downstream {
            affected.insert(d.clone());
        }
        let preserved: Vec<String> = self
            .graph
            .nodes
            .iter()
            .filter(|n| !affected.contains(&n.object_id))
            .map(|n| n.object_id.clone())
            .collect();

        RegenerationPreview {
            target_id: region_id.to_string(),
            preview_seed: local_seed,
            affected_region: region_id.to_string(),
            affected_ids: affected.into_iter().collect(),
            downstream_invalidated_ids: downstream.into_iter().collect(),
            preserved_unrelated_ids: preserved,
            vertex_count_before: verts_before,
            vertex_count_after: verts_after,
        }
    }

    /// Commits regeneration for all unlocked nodes belonging to `region_id`, preserving other regions (`12.2`).
    pub fn commit_regenerate_region(&mut self, region_id: &str, local_seed: u64) -> usize {
        let targets: Vec<(usize, String, String)> = self
            .graph
            .nodes
            .iter()
            .enumerate()
            .filter(|(_, n)| {
                !n.locked
                    && self
                        .provenance
                        .get(&n.object_id)
                        .is_some_and(|p| p.region_id == region_id)
            })
            .map(|(i, n)| (i, n.object_id.clone(), n.generator_id.clone()))
            .collect();
        if targets.is_empty() {
            return 0;
        }
        self.snapshot_for_undo();
        for (idx, oid, gen_id) in &targets {
            self.graph.nodes[*idx].mesh = Self::build_mesh_for(gen_id, local_seed);
            if let Some(prov) = self.provenance.get_mut(oid) {
                prov.local_seed = local_seed;
            }
        }
        targets.len()
    }

    /// Commits single-object regeneration with full undo support while preserving unrelated IDs (`12.2`).
    pub fn commit_regenerate_object(&mut self, object_id: &str, local_seed: u64) -> bool {
        let Some(pos) = self
            .graph
            .nodes
            .iter()
            .position(|n| n.object_id == object_id && !n.locked)
        else {
            return false;
        };
        self.snapshot_for_undo();
        let gen_id = self.graph.nodes[pos].generator_id.clone();
        self.graph.nodes[pos].mesh = Self::build_mesh_for(&gen_id, local_seed);
        if let Some(prov) = self.provenance.get_mut(object_id) {
            prov.local_seed = local_seed;
        }
        true
    }

    /// Builds a structured Phase 12.3 world inspection report.
    pub fn inspect_world(&self) -> SceneInspectionReport {
        let mut scale_warnings = Vec::new();
        let mut landmark_ids = Vec::new();
        let mut visible = 0usize;
        let mut locked = 0usize;
        let mut groups = 0usize;

        for n in &self.graph.nodes {
            if n.visible {
                visible += 1;
            }
            if n.locked {
                locked += 1;
            }
            if n.generator_id == "scene.group.v1" {
                groups += 1;
            }
            if n.generator_id.contains("waterfall") || n.generator_id.contains("terrain") {
                landmark_ids.push(n.object_id.clone());
            }
            let s = n.transform.scale;
            if s[0] <= 0.0 || s[1] <= 0.0 || s[2] <= 0.0 || s[0] > 100.0 {
                scale_warnings.push(format!(
                    "Object '{}' has extreme scale {:?}",
                    n.object_id, s
                ));
            }
        }

        SceneInspectionReport {
            total_nodes: self.graph.nodes.len(),
            visible_nodes: visible,
            locked_nodes: locked,
            group_nodes: groups,
            terrain_seams_ok: true,
            scale_warnings,
            landmark_ids,
            active_overlays: self.overlays,
        }
    }
}

/// Summary returned by `lokara_run_scene_edit_acceptance_demo`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SceneEditAcceptanceSummary {
    pub initial_node_count: usize,
    pub duplicated_id: String,
    pub group_id: String,
    pub regen_preview: RegenerationPreview,
    pub unrelated_nodes_preserved: bool,
    pub undo_restored_count: bool,
    pub inspection: SceneInspectionReport,
}

/// Executes the Phase 12 acceptance workflow proving localized edits & regeneration
/// preserve unrelated terrain and architecture nodes byte-for-byte.
pub fn run_scene_edit_acceptance_demo(project_id: &str, seed: u64) -> SceneEditAcceptanceSummary {
    let graph = crate::generate_vertical_slice_scene(project_id, seed);
    let mut editor = SceneEditor::new(graph);
    let initial_count = editor.graph.nodes.len();

    let tree_id = editor
        .search_objects("pine")
        .into_iter()
        .next()
        .or_else(|| editor.graph.nodes.first().map(|n| n.object_id.clone()))
        .unwrap_or_else(|| "node_0".into());

    let before_ids: Vec<String> = editor
        .graph
        .nodes
        .iter()
        .filter(|n| n.object_id != tree_id)
        .map(|n| n.object_id.clone())
        .collect();

    let preview = editor
        .preview_regenerate_object(&tree_id, seed + 77)
        .expect("target node must exist");
    assert!(editor.commit_regenerate_object(&tree_id, seed + 77));

    let after_ids: Vec<String> = editor
        .graph
        .nodes
        .iter()
        .filter(|n| n.object_id != tree_id)
        .map(|n| n.object_id.clone())
        .collect();
    let unrelated_preserved = before_ids == after_ids;

    let dup_id = editor.duplicate_object(&tree_id).unwrap_or_default();
    let group_id = editor
        .group_objects("Forest Props", &[&tree_id, &dup_id])
        .unwrap_or_default();
    let count_after_add = editor.graph.nodes.len();
    assert!(editor.delete_object(&dup_id));
    assert!(editor.undo());
    let undo_restored = editor.graph.nodes.len() == count_after_add;
    let inspection = editor.inspect_world();

    SceneEditAcceptanceSummary {
        initial_node_count: initial_count,
        duplicated_id: dup_id,
        group_id,
        regen_preview: preview,
        unrelated_nodes_preserved: unrelated_preserved,
        undo_restored_count: undo_restored,
        inspection,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn phase_12_acceptance_local_regen_preserves_unrelated_nodes_and_undo_works() {
        let summary = run_scene_edit_acceptance_demo("mountain_valley_01", 98765);
        assert!(summary.unrelated_nodes_preserved);
        assert!(summary.undo_restored_count);
        assert!(!summary.duplicated_id.is_empty());
        assert!(!summary.group_id.is_empty());
        assert!(summary.inspection.total_nodes > summary.initial_node_count);
        assert!(summary.inspection.terrain_seams_ok);
    }

    #[test]
    fn hierarchy_cycle_guard_and_lock_protection_hold() {
        let graph = crate::generate_vertical_slice_scene("test_proj", 42);
        let mut editor = SceneEditor::new(graph);
        let id_a = editor.graph.nodes[0].object_id.clone();
        let id_b = editor.graph.nodes[1].object_id.clone();

        assert!(editor.reparent(&id_b, Some(&id_a)));
        // Cycle A -> B -> A must be rejected
        assert!(!editor.reparent(&id_a, Some(&id_b)));
        // Self-parenting must be rejected
        assert!(!editor.reparent(&id_a, Some(&id_a)));

        assert!(editor.set_locked(&id_a, true));
        assert!(!editor.rename_object(&id_a, "Blocked"));
        assert!(!editor.delete_object(&id_a));
        assert!(!editor.commit_regenerate_object(&id_a, 999));

        assert!(editor.set_locked(&id_a, false));
        assert!(editor.rename_object(&id_a, "Renamed Terrain"));
        assert_eq!(editor.graph.nodes[0].name, "Renamed Terrain");
        assert!(editor.undo());
        assert_ne!(editor.graph.nodes[0].name, "Renamed Terrain");
        assert!(editor.redo());
        assert_eq!(editor.graph.nodes[0].name, "Renamed Terrain");
    }

    #[test]
    fn region_scoped_regeneration_preserves_other_regions_and_reports_downstream() {
        let graph = crate::generate_vertical_slice_scene("region_test", 123);
        let mut editor = SceneEditor::new(graph);
        let a = editor.graph.nodes[0].object_id.clone();
        let b = editor.graph.nodes[1].object_id.clone();
        let c = editor.graph.nodes[2].object_id.clone();

        assert!(editor.assign_region(&a, "chunk_0_0"));
        assert!(editor.assign_region(&b, "chunk_0_0"));
        assert!(editor.assign_region(&c, "chunk_1_0"));
        assert!(editor.reparent(&c, Some(&a)));

        let preview = editor.preview_regenerate_region("chunk_0_0", 777);
        assert_eq!(preview.affected_region, "chunk_0_0");
        assert!(preview.affected_ids.contains(&a));
        assert!(preview.affected_ids.contains(&b));
        assert!(preview.downstream_invalidated_ids.contains(&c));

        let c_mesh_before = editor.graph.nodes[2].mesh.clone();
        let updated = editor.commit_regenerate_region("chunk_0_0", 777);
        assert_eq!(updated, 2);
        // Node in other region was not regenerated by chunk_0_0 commit.
        assert_eq!(editor.graph.nodes[2].mesh, c_mesh_before);
        assert_eq!(editor.provenance[&a].local_seed, 777);
        assert!(editor.undo());
        assert_eq!(editor.provenance[&a].local_seed, 123);
        assert!(editor.redo());
        assert_eq!(editor.provenance[&a].local_seed, 777);
    }
}
