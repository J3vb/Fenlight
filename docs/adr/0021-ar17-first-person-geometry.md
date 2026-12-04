# 0021. AR-17 first-person geometry

- **Status:** accepted for the AR-17 first-person asset
- **Date:** 2026-12-04
- **Decided by:** the project owner approved a 38,000-triangle target and 45,000 ceiling for the AR-17 during art review.

## Context

The first-person rifle shows the optic, hands and magazine at camera distance. The model from art review contains 37,210 rifle and optic triangles and 5,584 arm triangles. Both AR-17 variants share it. The world mesh already serves third-person and co-op presentation.

## Decision

Use the approved first-person geometry under one enforced ceiling of 45,000 triangles, including arms, and 15 materials. The world mesh follows ADR 0014. Each set of three baked texture maps fits its 16 MiB source PNG limit. The color map retains the artist's bytes. The normal and ORM channels use 4K images with at most two levels of rounding per 8-bit channel before GPU compression.

## Consequences

The asset build reconstructs the animated scene from the checked-in source rig. CI checks the geometry, texture payload and reproducibility. The Godot tests exercise both variants with their game camera and HUD.

[Weapon workflow](../WORKFLOW.md) · [Baked gun textures](0014-baked-gun-textures.md)
