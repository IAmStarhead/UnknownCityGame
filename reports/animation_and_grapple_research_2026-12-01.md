# Research: character animation, grappling physics, and a replacement hero model

Date: 2026-12-01

## Findings

### Animation option: Quaternius Universal Animation Library

Official pack page: https://quaternius.com/packs/universalanimationlibrary.html

The pack describes 120+ retargetable humanoid clips, tested exports for Godot/Unity/Unreal, and includes crawling plus locomotion. It offers FBX, GLB, and Blender formats and declares CC0. The page distinguishes a free Standard subset from the full animation set, so confirm the desired crawl clip is included in the selected download before shipping it.

**Decision:** preferred source for replacing the current procedural wall-crawl pose once the exact clip is available. A retargetable crawl clip should be imported and validated against Batman's Mixamo-style skeleton and Biker's CC Base skeleton separately; the existing procedural clips remain a fallback. No external animation binary was added because the downloaded clip/version and its retarget result have not been verified in this project.

### Animation fallback/reference: Godot4-OpenAnimationLibraries

Repository: https://github.com/catprisbrey/Godot4-OpenAnimationLibraries

The repository contains ready-to-use Godot 4 animation libraries and bone maps. Its README explicitly warns that the source and target bone maps must be checked bone-by-bone; an incorrect mapping can animate only part of a character. The repository page inspected during this review did not expose a clear asset license, so its animation resources were not copied into this project.

### Grapple physics reference: grappling-hook-3d

Repository: https://github.com/ivan-resetnikov/grappling-hook-3d

This is an MIT-licensed Godot 4 add-on. Its controller raycasts to a target and accelerates the player toward the hook every physics frame. That is a useful minimal reference, but it does not by itself model a taut, swinging cable with winch length and radial damping. This project therefore keeps the existing spring/damper plus automatic winch model rather than replacing it with the pull-only controller.

The grappling behavior in this project now preserves tangential swing velocity, continuously shortens the cable, releases near the anchor, and draws the cable from the Batman launcher muzzle when present. The new wall-follow correction keeps a controlled body-to-wall clearance instead of constantly shoving the capsule into the wall.

### Game-feel reference: Just Cause Grappling Hook Remake

Project page: https://oliver-andersen.se/just-cause-grappling-hook-remake/

This is a small Unreal Engine 4 Blueprint remake specifically focused on Just Cause traversal. It supports ground, wall, and ceiling targets. Its author documents two relevant pitfalls: grappling flight can be blocked by world collision or clip through obstacles if collision is disabled, and a wall-attached character/camera needs its orientation and camera offset derived from the hit surface normal. It also separates arrival behavior by surface: stand/release on reachable ground, stay attached to walls or ceilings, and blend into a standing position when the wall target is near the floor.

The project page describes a prototype and videos, not a downloadable reusable code/asset package, so it is used as a design reference rather than copied. The current implementation adopts a conservative version of the guidance: keep collision enabled, retarget a blocked line to the first blocking surface, use a shorter arrival distance for walls than ground, and remove velocity into a wall on arrival while preserving along-wall motion. Full wall/ceiling cling transitions remain future work.

The current grapple now begins with the measured span from the player cable pivot to the hit point (no artificial 2/3-length snap), automatically reels that span in, applies only pulling tension when stretched, and leaves velocity tangent to the cable intact. Manual release preserves momentum and adds only a modest optional boost.

### Optional character model: Quaternius Universal Base Characters

Official pack page: https://quaternius.com/packs/universalbasecharacters.html

The pack describes six animation-friendly humanoid models, including Superhero proportions, with a humanoid rig compatible with the Universal Animation Library. It offers FBX/glTF and declares CC0; the page distinguishes the free subset from the full pack.

**Decision:** promising optional replacement/prototype model if the current Batman asset remains visually unsuitable. It is not a Batman likeness and should not silently replace the current Batman/Biker choices. No model was imported in this change; a selected model needs to be downloaded and checked for Godot import, material dependencies, scale, rig, and license manifest first.

## Changes motivated by the screenshot

- Reduced the procedural bracer's dimensions and changed the cable origin to the launcher muzzle so the attachment is less likely to dominate the close-up and the rope visibly connects to the device.
- Changed wall crawl from a constant inward force to a bounded proportional correction around a 0.55 m clearance; this should reduce mesh clipping at the wall while retaining surface following.
- Added a headless wall probe/state/correction regression check.

## Verification boundary

Godot headless tests can verify wall ray acquisition, the clearance correction direction, animation state selection, and the grapple winch. They cannot confirm final visual proportions, skinning quality, or animation artistry. Those still require an in-game visual pass with the chosen downloaded assets.
