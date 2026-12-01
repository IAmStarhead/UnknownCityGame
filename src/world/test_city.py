"""Procedural low-poly test city made entirely from Ursina primitives."""

from ursina import Entity, color


_BUILDING_PLOTS = [
    (-28, -28), (-14, -28), (14, -28), (28, -28),
    (-28, -14), (-14, -14), (14, -14), (28, -14),
    (-28, 14), (-14, 14), (14, 14), (28, 14),
    (-28, 28), (-14, 28), (14, 28), (28, 28),
    (-42, -7), (42, 7),
]


def create_test_city():
    """Build and return the static graybox city entities."""
    city = []

    # The ground's top surface is at y=0, matching the player's spawn height.
    city.append(Entity(
        name="city_ground", model="cube", color=color.rgb32(112, 116, 119),
        scale=(112, 0.2, 112), position=(0, -0.1, 0), collider="box",
    ))

    # Broad asphalt strips form a simple, readable street grid.
    road_color = color.rgb32(70, 73, 76)
    for x in (-35, -21, -7, 7, 21, 35):
        city.append(Entity(
            name="street_x", model="cube", color=road_color,
            scale=(5.5, 0.025, 108), position=(x, 0.012, 0),
        ))
    for z in (-35, -21, -7, 7, 21, 35):
        city.append(Entity(
            name="street_z", model="cube", color=road_color,
            scale=(108, 0.025, 5.5), position=(0, 0.014, z),
        ))

    # Pale sidewalk strips help distinguish lots from the asphalt.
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

    heights = (7, 11, 15, 9, 19, 13, 8, 17, 12, 22, 10, 15, 20, 8, 13, 18, 11, 16)
    facades = (
        color.rgb32(150, 153, 155), color.rgb32(161, 162, 160),
        color.rgb32(140, 145, 148), color.rgb32(170, 169, 164),
    )
    for index, (x, z) in enumerate(_BUILDING_PLOTS):
        height = heights[index % len(heights)]
        width = 8.2 if index % 3 else 9.0
        depth = 8.2 if index % 2 else 9.0
        city.append(Entity(
            name=f"building_{index + 1:02d}", model="cube",
            color=facades[index % len(facades)],
            scale=(width, height, depth),
            position=(x, height / 2, z), collider="box",
        ))

    return city
