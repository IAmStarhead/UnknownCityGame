"""Download the prototype's small, CC0 asset subset from public GitHub mirrors.

Assets are intentionally kept in assets_heavy/ (gitignored). The game still
runs with its primitive fallbacks when this installer has not been run.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import struct
import sys
import urllib.error
import urllib.request
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
ASSET_ROOT = ROOT / "assets_heavy"
CACHE_ROOT = ASSET_ROOT / ".downloads"
API = "https://api.github.com/repos"
USER_AGENT = "UnknownCityGame-free-assets/1.0"

# Git blob object IDs pin immutable file contents. The upstream notices and
# licenses are documented in ASSET_CREDITS.md.
ASSETS = [
    # CC0 MakeHuman/MPFB2 player mesh and Quaternius CC0 clips retargeted to it.
    ("sthak34-sudo/UIC-campus-game", "a392a33a4f3d62d35ee13e1790fa9bc81cd6fd21", ".downloads/player_base.source.glb"),
    ("sthak34-sudo/UIC-campus-game", "73e11343d30df980e315485dc2dcbe77d85ef8c8", ".downloads/player_anims.source.glb"),
    # Kenney City Builder road tiles and suburban buildings, CC0.
    ("RezLala/Render3DLibrary", "e1aefd68834d1aee8c55988010b3f58021bd6a5a", "city/buildings/suburban/building-garage.glb"),
    ("RezLala/Render3DLibrary", "1089f1c6c17efc8e4eef1b92f5c2db40afc71f84", "city/buildings/suburban/building-small-a.glb"),
    ("RezLala/Render3DLibrary", "3848801104f7db1067b4ceb16d95ccf6316ce7b4", "city/buildings/suburban/building-small-b.glb"),
    ("RezLala/Render3DLibrary", "53aca04abf29d4f3ed586316e992c9e257b85e0e", "city/buildings/suburban/building-small-c.glb"),
    ("RezLala/Render3DLibrary", "187188e2d729e4c46529419078507dace8ef481e", "city/buildings/suburban/building-small-d.glb"),
    ("RezLala/Render3DLibrary", "60b5c2fb571dd6289a5bf8d19baa47de4b001183", "city/roads/road-intersection.glb"),
    ("RezLala/Render3DLibrary", "02563f4a0a8293fe37b177ddc9d8683e52068740", "city/roads/road-straight-lightposts.glb"),
    ("RezLala/Render3DLibrary", "c4a234dec3f57da2fdbf59ab3a286eb161d124b1", "city/roads/road-straight.glb"),
    # Kenney City Kit Commercial, CC0.
    ("RezLala/Render3DLibrary", "25b314c1b17f66c9d53abec0b27a88d994ded6af", "city/buildings/commercial/building_a.glb"),
    ("RezLala/Render3DLibrary", "3f5282b7f0c1a0b2dd640f3ed1b848defead904d", "city/buildings/commercial/building_c.glb"),
    ("RezLala/Render3DLibrary", "beb753e904620745433fb0182b4d5180287beba5", "city/buildings/commercial/building_e.glb"),
    ("RezLala/Render3DLibrary", "a794c63df0d7e814b0f4e82e85d95bec092b6a87", "city/buildings/commercial/skyscraper_a.glb"),
    ("RezLala/Render3DLibrary", "3ee46904a7bea8a4990ddb12cda2a5a7a6a58fbe", "city/buildings/commercial/skyscraper_b.glb"),
    ("RezLala/Render3DLibrary", "b16f5b40aee81ff33b40abda49cc223c52a17996", "city/roads/Textures/colormap.png"),
    ("RezLala/Render3DLibrary", "d0e5dfb77a7f2b396c85fa046d83eea4ad97a5f8", "city/buildings/commercial/Textures/Colormap.png"),
]


def fetch_git_blob(repository: str, sha: str) -> bytes:
    url = f"{API}/{repository}/git/blobs/{sha}"
    request = urllib.request.Request(
        url,
        headers={"Accept": "application/vnd.github+json", "User-Agent": USER_AGENT},
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            payload = json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")[:500]
        raise RuntimeError(f"GitHub asset request failed ({error.code}) for {url}: {detail}") from error
    if payload.get("encoding") != "base64" or not payload.get("content"):
        raise RuntimeError(f"GitHub did not return a base64 blob for {repository}@{sha}")
    content = base64.b64decode(payload["content"])
    actual_sha = hashlib.sha1(f"blob {len(content)}\0".encode() + content).hexdigest()
    if actual_sha != sha:
        raise RuntimeError(f"Integrity check failed for {repository}@{sha}: got {actual_sha}")
    return content


def read_glb(data: bytes) -> tuple[dict, bytes]:
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError("Not a valid GLB file")
    version, total_length = struct.unpack_from("<II", data, 4)
    if version != 2 or total_length > len(data):
        raise ValueError("Unsupported or truncated GLB file")
    cursor = 12
    document = None
    binary = b""
    while cursor < total_length:
        length, chunk_type = struct.unpack_from("<I4s", data, cursor)
        cursor += 8
        chunk = data[cursor:cursor + length]
        cursor += length
        if chunk_type == b"JSON":
            document = json.loads(chunk.decode("utf-8").rstrip(" \t\r\n\0"))
        elif chunk_type == b"BIN\0":
            binary = chunk
    if document is None:
        raise ValueError("GLB has no JSON chunk")
    return document, binary


def write_glb(path: Path, document: dict, binary: bytes) -> None:
    json_chunk = json.dumps(document, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    json_chunk += b" " * ((-len(json_chunk)) % 4)
    binary += b"\0" * ((-len(binary)) % 4)
    total = 12 + 8 + len(json_chunk) + 8 + len(binary)
    payload = (
        struct.pack("<4sII", b"glTF", 2, total)
        + struct.pack("<I4s", len(json_chunk), b"JSON") + json_chunk
        + struct.pack("<I4s", len(binary), b"BIN\0") + binary
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(payload)


def prepare_player_mesh(source: Path, destination: Path) -> None:
    document, binary = read_glb(source.read_bytes())

    # Panda3D's GLTF loader does not decode the source KTX2 textures. Keep the
    # original CC0 mesh/rig, select its highest LOD, and supply safe flat colors
    # so the character still looks like a person instead of white geometry.
    for node in document.get("nodes", []):
        if node.get("name") in {"player_LOD1", "player_LOD2", "player_LOD3"}:
            node.pop("mesh", None)
    document["meshes"] = document.get("meshes", [])[:1]

    material_colors = {
        "skin": (0.72, 0.49, 0.34, 1.0),
        "eyes": (0.12, 0.055, 0.03, 1.0),
        "eyebrows": (0.12, 0.07, 0.045, 1.0),
        "eyelashes": (0.08, 0.045, 0.03, 1.0),
        "hair": (0.09, 0.055, 0.035, 1.0),
        "outfit": (0.12, 0.25, 0.42, 1.0),
        "shoes": (0.07, 0.075, 0.09, 1.0),
    }
    for material in document.get("materials", []):
        pbr = material.setdefault("pbrMetallicRoughness", {})
        pbr.pop("baseColorTexture", None)
        pbr["baseColorFactor"] = material_colors.get(
            material.get("name", ""), (0.5, 0.5, 0.5, 1.0)
        )
        for texture_key in ("metallicRoughnessTexture", "normalTexture", "occlusionTexture", "emissiveTexture"):
            material.pop(texture_key, None)
    document.pop("images", None)
    document.pop("textures", None)
    document.pop("samplers", None)
    for extension_key in ("extensionsUsed", "extensionsRequired"):
        document[extension_key] = [
            extension for extension in document.get(extension_key, [])
            if extension != "KHR_texture_basisu"
        ]
        if not document[extension_key]:
            document.pop(extension_key, None)

    write_glb(destination, document, binary)


def prepare_animation_bundle(source: Path, destination: Path) -> None:
    document, binary = read_glb(source.read_bytes())
    if not document.get("skins"):
        # The CC0 source GLB contains the retargeted clips and matching bone
        # nodes but no mesh. Add the joint declaration Panda3D Actor expects.
        roots = set(range(len(document.get("nodes", []))))
        for node in document.get("nodes", []):
            roots.difference_update(node.get("children", []))
        root = min(roots) if roots else 0
        document["skins"] = [{
            "name": "player_rig",
            "skeleton": root,
            "joints": list(range(len(document.get("nodes", [])))),
        }]
    write_glb(destination, document, binary)


def prepare_godot_character(body_path: Path, animation_path: Path, destination: Path) -> None:
    """Combine the matching CC0 mesh and animation-only GLB for Godot import."""
    document, binary = read_glb(body_path.read_bytes())
    animation_document, animation_binary = read_glb(animation_path.read_bytes())

    body_nodes = {
        node["name"]: index
        for index, node in enumerate(document.get("nodes", []))
        if node.get("name")
    }
    animation_nodes = animation_document.get("nodes", [])
    node_remap = {}
    for index, node in enumerate(animation_nodes):
        node_name = node.get("name")
        if node_name not in body_nodes:
            raise ValueError(f"Animation node {node_name!r} is absent from the player rig")
        node_remap[index] = body_nodes[node_name]

    view_offset = len(document.get("bufferViews", []))
    accessor_offset = len(document.get("accessors", []))
    binary_offset = len(binary)

    for view in animation_document.get("bufferViews", []):
        view["byteOffset"] = binary_offset + view.get("byteOffset", 0)
        view["buffer"] = 0
    for accessor in animation_document.get("accessors", []):
        if "bufferView" in accessor:
            accessor["bufferView"] += view_offset
    for animation in animation_document.get("animations", []):
        for sampler in animation.get("samplers", []):
            sampler["input"] += accessor_offset
            sampler["output"] += accessor_offset
        for channel in animation.get("channels", []):
            channel["sampler"] = channel.get("sampler", 0)
            channel["target"]["node"] = node_remap[channel["target"]["node"]]

    document.setdefault("bufferViews", []).extend(animation_document.get("bufferViews", []))
    document.setdefault("accessors", []).extend(animation_document.get("accessors", []))
    document.setdefault("animations", []).extend(animation_document.get("animations", []))
    document["buffers"] = [{"byteLength": len(binary) + len(animation_binary)}]
    document["asset"]["generator"] = "UnknownCityGame CC0 GLB combiner"
    combined = binary + animation_binary
    write_glb(destination, document, combined)


def install(force: bool = False) -> None:
    raw_paths: dict[str, Path] = {}
    for index, (repository, sha, relative_path) in enumerate(ASSETS, start=1):
        destination = ASSET_ROOT / relative_path
        if relative_path.startswith(".downloads/"):
            destination = ASSET_ROOT / relative_path
            raw_paths[relative_path] = destination
        if destination.exists() and not force:
            print(f"[{index}/{len(ASSETS)}] present: {relative_path}")
            continue
        print(f"[{index}/{len(ASSETS)}] fetching {relative_path} ...")
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(fetch_git_blob(repository, sha))

    # Kenney's two CC0 packs reuse these atlas files in their GLBs.
    suburban_texture = ASSET_ROOT / "city/buildings/suburban/Textures/colormap.png"
    road_texture = ASSET_ROOT / "city/roads/Textures/colormap.png"
    if road_texture.exists() and not suburban_texture.exists():
        suburban_texture.parent.mkdir(parents=True, exist_ok=True)
        suburban_texture.write_bytes(road_texture.read_bytes())

    # Prepare Panda3D-compatible final character files from the pinned sources.
    player_source = ASSET_ROOT / ".downloads/player_base.source.glb"
    anim_source = ASSET_ROOT / ".downloads/player_anims.source.glb"
    if not player_source.exists() or not anim_source.exists():
        raise RuntimeError("Character source downloads are missing; rerun without deleting assets_heavy/.downloads")
    player_mesh = ASSET_ROOT / "characters/player_base.glb"
    player_animations = ASSET_ROOT / "characters/player_anims_cc0.glb"
    prepare_player_mesh(player_source, player_mesh)
    prepare_animation_bundle(anim_source, player_animations)
    prepare_godot_character(
        player_mesh, player_animations,
        ASSET_ROOT / "characters/player_godot.glb",
    )

    print("\nFree CC0 assets installed under assets_heavy/.")
    print("Run: python main.py")


def main() -> int:
    parser = argparse.ArgumentParser(description="Install pinned free CC0 assets for UnknownCityGame")
    parser.add_argument("--force", action="store_true", help="redownload all pinned files")
    args = parser.parse_args()
    try:
        install(force=args.force)
    except Exception as error:
        print(f"Asset installation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
