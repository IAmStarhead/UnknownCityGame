"""City block generator with optional CC0 Kenney road/building assets."""

from pathlib import Path

from ursina import Entity, application, color


_ROOT = Path(__file__).resolve().parents[2]
_CITY_ASSETS = _ROOT / "assets_heavy" / "city"
_BUILDING_PLOTS = [
    (-28, -28), (-14, -28), (14, -28), (28, -28),
    (-28, -14), (-14, -14), (14, -14), (28, -14),
    (-28, 14), (-14, 14), (14, 14), (28, 14),
    (-28, 28), (-14, 28), (14, 28), (28, 28),
    (-42, -7), (42, 7),
]
_MODEL_BOUNDS = {}


def _bounds_for_model(path):
    key = str(path)
    if key not in _MODEL_BOUNDS:
        model = application.base.loader.loadModel(key)
        bounds = model.getTightBounds()
        model.removeNode()
        if not bounds:
            raise ValueError(f"Model has no geometry: {path}")
        low, high = bounds
        _MODEL_BOUNDS[key] = (low, high)
    return _MODEL_BOUNDS[key]


def _spawn_building(city, path, name, x, z, max_width, max_height, max_depth, fallback_color):
    if path.is_file():
        try:
            low, high = _bounds_for_model(path)
            source_size = high - low
            factor = min(
                max_width / max(source_size.x, 0.001),
                max_height / max(source_size.y, 0.001),
                max_depth / max(source_size.z, 0.001),
            )
            building = Entity(
                name=name, model=path.relative_to(_ROOT).as_posix(), position=(x, -low.y * factor, z),
                scale=factor, collider="box",
            )
            building.uses_asset_model = bool(building.model)
            city.append(building)
            return
        except Exception as error:
            print(f"Could not load city model {path.name}: {error}; using a block.")

    height = max_height * 0.72
    building = Entity(
        name=name, model="cube", color=fallback_color,
        scale=(max_width, height, max_depth),
        position=(x, height / 2, z), collider="box",
    )
    building.uses_asset_model = False
    city.append(building)


def _spawn_road_tile(city, path, position, scale, rotation_y=0, name="city_road"):
    if path.is_file():
        try:
            city.append(Entity(
                name=name, model=path.relative_to(_ROOT).as_posix(), position=position,
                scale=scale, rotation_y=rotation_y,
            ))
            return True
        except Exception as error:
            print(f"Could not load road model {path.name}: {error}")
    return False


def create_test_city():
    """Build and return the world entities; all downloaded assets have safe fallbacks."""
    city = []

    city.append(Entity(
        name="city_ground", model="cube", color=color.rgb32(112, 116, 119),
        scale=(112, 0.2, 112), position=(0, -0.1, 0), collider="box",
    ))

    road_x = (-35, -21, -7, 7, 21, 35)
    road_z = road_x
    lane_spacing = 14
    midpoints = tuple((road_x[i] + road_x[i + 1]) / 2 for i in range(len(road_x) - 1))
    straight = _CITY_ASSETS / "roads" / "road-straight.glb"
    intersection = _CITY_ASSETS / "roads" / "road-intersection.glb"
    lightposts = _CITY_ASSETS / "roads" / "road-straight-lightposts.glb"
    has_road_assets = straight.is_file() and intersection.is_file()

    if has_road_assets:
        # Tile the small CC0 road kit into a complete, walkable city grid.
        for x in road_x:
            for z in road_z:
                _spawn_road_tile(
                    city, intersection, (x, 0.015, z), (5.5, 1, 5.5),
                    name="road_intersection",
                )
            for segment_index, z in enumerate(midpoints):
                use_lights = lightposts.is_file() and segment_index == 2 and x in (-35, 35)
                model = lightposts if use_lights else straight
                model_scale = (5.5, 4, lane_spacing) if use_lights else (5.5, 1, lane_spacing)
                _spawn_road_tile(
                    city, model, (x, 0.015, z), model_scale,
                    name="road_streetlights" if use_lights else "road_straight",
                )
        for z in road_z:
            for segment_index, x in enumerate(midpoints):
                use_lights = lightposts.is_file() and segment_index == 2 and z in (-35, 35)
                model = lightposts if use_lights else straight
                model_scale = (5.5, 4, lane_spacing) if use_lights else (5.5, 1, lane_spacing)
                _spawn_road_tile(
                    city, model, (x, 0.016, z), model_scale,
                    rotation_y=90, name="road_streetlights" if use_lights else "road_straight",
                )
    else:
        road_color = color.rgb32(70, 73, 76)
        for x in road_x:
            city.append(Entity(
                name="street_x", model="cube", color=road_color,
                scale=(5.5, 0.025, 108), position=(x, 0.012, 0),
            ))
        for z in road_z:
            city.append(Entity(
                name="street_z", model="cube", color=road_color,
                scale=(108, 0.025, 5.5), position=(0, 0.014, z),
            ))

    # Simple sidewalks fit the gaps between the road tiles and building plots.
    sidewalk_color = color.rgb32(142, 145, 147)
    for x in (-31.8, -24.2, -17.8, -10.2, 10.2, 17.8, 24.2, 31.8):
        city.append(Entity(
            name="sidewalk", model="cube", color=sidewalk_color,
            scale=(1.1, 0.08, 108), position=(x, 0.045, 0),
        ))
    for z in (-31.8, -24.2, -17.8, -10.2, 10.2, 17.8, 24.2, 31.8):
        city.append(Entity(
            name="sidewalk", model="cube", color=sidewalk_color,
            scale=(108, 0.08, 1.1), position=(0, 0.045, z),
        ))

    suburban = _CITY_ASSETS / "buildings" / "suburban"
    commercial = _CITY_ASSETS / "buildings" / "commercial"
    house_assets = [
        suburban / "building-small-a.glb",
        suburban / "building-small-b.glb",
        suburban / "building-small-c.glb",
        suburban / "building-small-d.glb",
        suburban / "building-garage.glb",
    ]
    tower_assets = [
        commercial / "building_a.glb",
        commercial / "building_c.glb",
        commercial / "building_e.glb",
        commercial / "skyscraper_a.glb",
        commercial / "skyscraper_b.glb",
    ]
    desired_heights = (8, 11, 14, 10, 18, 13, 9, 17, 12, 22, 10, 16, 20, 8, 14, 19, 11, 16)
    facade_colors = (
        color.rgb32(150, 153, 155), color.rgb32(161, 162, 160),
        color.rgb32(140, 145, 148), color.rgb32(170, 169, 164),
    )

    for index, (x, z) in enumerate(_BUILDING_PLOTS):
        height = desired_heights[index]
        width = 8.2 if index % 3 else 8.5
        depth = 8.2 if index % 2 else 8.5
        assets = house_assets if height <= 14 else tower_assets
        model_path = assets[index % len(assets)]
        _spawn_building(
            city, model_path, f"building_{index + 1:02d}", x, z,
            max_width=width, max_height=height, max_depth=depth,
            fallback_color=facade_colors[index % len(facade_colors)],
        )

    return city
