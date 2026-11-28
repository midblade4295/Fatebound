"""The open world for Squadron Skies: a stretch of the Channel coast eighty
kilometres long, with six airfields and a scatter of villages (Blender 4.x).

Run it from Blender's Scripting tab, or headless:
    blender --background --python open_world.py
It writes two files into assets/models/world:
    world_terrain.glb   the land, cut into tiles (Terrain_<row>_<column>), and
                        each airfield's runways, paint and markers
    world_ground.json   the height of the land for the game to look up (see
                        scripts/world/ground_map.gd), and where everything is:
                        every airfield and every village, by name

It is coast_world.py writ large: the same noise, the same sheer chalk
cliffs with the sea to the east, the same vertex colours for the same
terrain shader, the same real-scale runways. What changes is the scale.
The grid is 125 m (a countryside this size at the arena's 25 m would be six
million triangles), so the hills are broader; the land is cut into tiles so
that what is out of sight is not drawn; and the level ground round each
airfield is part of the land (aeroplanes stand on it by arithmetic, and no
longer need it to be a collider of its own).

The airfields carry the names of fighter stations of 1940 and lie roughly
as those lay to one another, but this is not a map of Kent.

Blender is Z-up and +Y is north; in the game +Y becomes -Z.
"""

import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import coast_world as cw   # noqa: E402  (the arena's generator: its noise, runways and helpers)

# --------------------------------------------------------------------------
# Settings
# --------------------------------------------------------------------------
SEED = 7
CELL = 125.0                # metres between grid lines
NORTH_SOUTH = 80000.0       # the map is this long, north to south
WEST_EDGE = -40000.0        # and the land runs from here ...
COAST_X = 8000.0            # ... east to the cliffs, which are about here
COAST_WANDER = (2600.0, 14000.0, 520.0, 2600.0)   # two sizes of headland and bay: (how far, how long) each
SEA_CELLS = 22              # beyond the cliffs the sea bed is meshed this many cells out,
SEA_GROWTH = 1.24           # each bigger than the last
TILE = 64                   # cells along each side of a tile of land: 8 km
LAND_BASE = 72.0
DOWNS_HEIGHT = 95.0         # the long ridges of the downs, ten kilometres and more from crest to crest
HILL_HEIGHT = 58.0          # hills on them
FOLD_HEIGHT = 12.0          # and folds on those
INLAND_RISE = 0.0035        # the country climbs toward the west

FLAT_INNER = 330.0          # ground within this of a runway is dead level (more than Airfield.LEVEL_REACH and a grid cell)
FLAT_OUTER = 1400.0         # and has eased back into the hills by here
VILLAGE_FLAT = (260.0, 800.0)

# name, centre (x, y), heading of the main runway in degrees clockwise from north.
AIRFIELDS = [
    ("Hawkinge", (3500.0, -21000.0), 40.0),      # the forward field, almost on the cliffs
    ("Lympne", (-6000.0, -31500.0), 90.0),
    ("Manston", (2500.0, 25000.0), 110.0),
    ("Detling", (-13000.0, 5000.0), 60.0),
    ("WestMalling", (-23000.0, -9000.0), 30.0),
    ("BigginHill", (-33000.0, 15000.0), 80.0),   # the sector station, far inland
]
VILLAGES = [
    ("Elmstead", (-2500.0, -15500.0)), ("Chalkwell", (4800.0, -8000.0)), ("Wyebourne", (-9500.0, -22000.0)),
    ("Oxney", (-15500.0, -30000.0)), ("Barrow Green", (-19000.0, 1500.0)), ("St Mary's Marsh", (-4500.0, 14500.0)),
    ("Lark Hill", (-27000.0, 6000.0)), ("Hythe Cross", (1500.0, 33000.0)), ("Fordwater", (-11500.0, 24000.0)),
    ("Ashby Down", (-30500.0, -22000.0)),
]

# Towns: bigger than villages, with streets, shops, a church and (for the
# city) a cathedral. name, centre (x, y), radius of the built-up area (m), kind.
# A coastal town's x is given as metres back from the cliffs instead (a
# negative number), since the coast is not known until it is made.
TOWNS = [
    ("Kingsbury", (-15000.0, -14000.0), 650.0, "city"),
    ("Ashwell Market", (-24000.0, -26000.0), 450.0, "town"),
    ("Medbridge", (-29000.0, 27000.0), 500.0, "town"),
    ("Tenterholt", (-35000.0, -33000.0), 420.0, "town"),
    ("Sevenbourne", (-36500.0, 0.0), 440.0, "town"),
    ("Folkhaven", (-1700.0, -2000.0), 450.0, "town"),
    ("Northgate", (-1500.0, 19000.0), 430.0, "town"),
]
# Landmarks: name, kind, place (x, y; a negative x is metres back from the
# cliffs), how much ground to level round it (m).
LANDMARKS = [
    ("Swingate Chain Home", "radar", (-480.0, -24500.0), 190.0),
    ("Pevenham Chain Home", "radar", (-520.0, 9500.0), 190.0),
    ("South Foreland Light", "lighthouse", (-70.0, -16500.0), 45.0),
    ("North Foreland Light", "lighthouse", (-70.0, 29500.0), 45.0),
    ("Castle Down", "castle", (-520.0, -6500.0), 170.0),
    ("Martello Tower No. 3", "martello", (-140.0, -36500.0), 35.0),
    ("Martello Tower No. 7", "martello", (-140.0, -33500.0), 35.0),
    ("Martello Tower No. 9", "martello", (-140.0, -30000.0), 35.0),
    ("Whitfield Mill", "windmill", (-8000.0, -5000.0), 35.0),
    ("Stelling Mill", "windmill", (-20000.0, 15000.0), 35.0),
    ("Herne Mill", "windmill", (-3000.0, 25500.0), 35.0),
    ("Woodchurch Mill", "windmill", (-27500.0, -15000.0), 35.0),
    ("Observer Post K.3", "observer", (-18500.0, -5000.0), 40.0),
    ("Marsh Searchlight Battery", "searchlight", (-1500.0, -36000.0), 70.0),
    ("Barham Gun Site", "flak", (-11000.0, 13500.0), 80.0),
]

EXPORT_DIR = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "models", "world"))


def tile_mesh(name, verts, faces, colours, normals):
    """A mesh from some of the land's faces, keeping the whole land's
    normals so that no seam shows where two tiles meet."""
    used = np.unique(faces)
    remap = np.zeros(len(verts), dtype=np.int64)
    remap[used] = np.arange(len(used))
    faces = remap[faces]
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(used))
    mesh.vertices.foreach_set("co", verts[used].ravel())
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(0, faces.size, 4))
    mesh.polygons.foreach_set("loop_total", np.full(len(faces), 4))
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), dtype=bool))
    mesh.update(calc_edges=True)
    mesh.validate()
    paint = mesh.color_attributes.new(name="Col", type='BYTE_COLOR', domain='CORNER')
    paint.data.foreach_set("color", colours.ravel())
    mesh.color_attributes.active_color = paint
    mesh.color_attributes.render_color_index = 0
    mesh.normals_split_custom_set_from_vertices([tuple(normal) for normal in normals[used]])
    return mesh


def build_land(collection):
    rows = np.arange(-NORTH_SOUTH * 0.5, NORTH_SOUTH * 0.5 + 1.0, CELL)
    land_columns = np.arange(WEST_EDGE, COAST_X + 1.0, CELL)
    lip = len(land_columns) - 1
    sea_columns = COAST_X + cw.CLIFF_LEAN + np.cumsum(CELL * SEA_GROWTH ** np.arange(0, SEA_CELLS))
    sea_columns = np.concatenate(([COAST_X + cw.CLIFF_LEAN], sea_columns))
    row_count, column_count = len(rows), len(land_columns) + len(sea_columns)
    y = np.repeat(rows[:, None], column_count, axis=1)
    # The coast: one column of the grid lies along the lip of the cliffs for
    # the whole length of the map, and the next is at their foot.
    far, long, near, short = COAST_WANDER
    coast = COAST_X + far * cw.fbm(rows * 0.0, rows, long, 3, SEED + 7) + near * cw.fbm(rows * 0.0, rows, short, 3, SEED + 19)
    land_share = (land_columns - WEST_EDGE) / (COAST_X - WEST_EDGE)
    sea_share = (sea_columns - sea_columns[0]) / (sea_columns[-1] - sea_columns[0])
    east = float(sea_columns[-1]) + far
    x = np.empty_like(y)
    x[:, :lip + 1] = WEST_EDGE + (coast[:, None] - WEST_EDGE) * land_share[None, :]
    x[:, lip + 1:] = coast[:, None] + cw.CLIFF_LEAN + (east - coast[:, None] - cw.CLIFF_LEAN) * sea_share[None, :]
    from_coast = x - coast[:, None]

    land = LAND_BASE + DOWNS_HEIGHT * cw.fbm(x, y, 11000.0, 4, SEED + 3) + HILL_HEIGHT * cw.fbm(x, y, 2400.0, 4, SEED) \
        + FOLD_HEIGHT * cw.fbm(x, y, 700.0, 2, SEED + 101)
    land += INLAND_RISE * np.clip(-(x - 2000.0), 0.0, None)
    land = np.maximum(land, 24.0)

    # Level each airfield, and the green of each village.
    site_distance = np.full(x.shape, np.inf)
    airfields = {}
    for name, centre, heading in AIRFIELDS:
        row = int(np.argmin(np.abs(rows - centre[1])))
        assert centre[0] < coast[row] - 2500.0, "%s is too near the sea" % name
        distance = cw.distance_to_runways(x, y, cw.airfield_ground(centre, heading, cw.APPROACH_LEVEL))
        elevation = round(float(land[distance < FLAT_INNER].mean()), 1)
        land = land + (elevation - land) * (1.0 - cw.smoothstep(FLAT_INNER, FLAT_OUTER, distance))
        site_distance = np.minimum(site_distance, distance)
        airfields[name] = {"x": centre[0], "y": centre[1], "heading": heading, "elevation": elevation}
    def place_of(spot):
        """A site's (x, y): a negative x is metres back from the cliffs."""
        sx, sy = spot
        if sx < 0.0 and sx > -3000.0:
            row = int(np.argmin(np.abs(rows - sy)))
            return float(coast[row] + sx), sy
        return sx, sy

    def level(centre, flat, outer):
        nonlocal land, site_distance
        distance = np.hypot(x - centre[0], y - centre[1])
        elevation = round(float(land[distance < max(flat, CELL * 0.75)].mean()), 1)
        blend = 1.0 - cw.smoothstep(flat, outer, distance)
        # Only the land: the cliff edge and the sea bed stay as they are.
        blend = np.where(from_coast <= 1e-3, blend, 0.0)
        land = land + (elevation - land) * blend
        site_distance = np.minimum(site_distance, distance - flat)
        return elevation

    towns = []
    for name, spot, radius, kind in TOWNS:
        cx, cy = place_of(spot)
        row = int(np.argmin(np.abs(rows - cy)))
        assert cx < coast[row] - 900.0, "%s is too near the sea" % name
        elevation = level((cx, cy), radius, radius * 2.4)
        towns.append({"name": name, "kind": kind, "x": round(cx, 1), "y": cy, "radius": radius, "elevation": elevation})
    landmarks = []
    for name, kind, spot, flat in LANDMARKS:
        cx, cy = place_of(spot)
        row = int(np.argmin(np.abs(rows - cy)))
        assert cx < coast[row] - 30.0, "%s is in the sea" % name
        elevation = level((cx, cy), flat, flat * 3.0)
        landmarks.append({"name": name, "kind": kind, "x": round(cx, 1), "y": cy, "elevation": elevation,
                          "coast_x": round(float(coast[row]), 1)})

    villages = []
    for name, centre in VILLAGES:
        row = int(np.argmin(np.abs(rows - centre[1])))
        assert centre[0] < coast[row] - 1200.0, "%s is too near the sea" % name
        distance = np.hypot(x - centre[0], y - centre[1])
        elevation = round(float(land[distance < VILLAGE_FLAT[0]].mean()), 1)
        land = land + (elevation - land) * (1.0 - cw.smoothstep(VILLAGE_FLAT[0], VILLAGE_FLAT[1], distance))
        villages.append({"name": name, "x": centre[0], "y": centre[1], "elevation": elevation})

    # (The lip itself is land: it lies exactly on the coast, give or take the
    # last bit of rounding.)
    height = np.where(from_coast > 1e-3, np.maximum(-5.0 - 0.035 * from_coast, -70.0), land)
    verts = np.stack((x.ravel(), y.ravel(), height.ravel()), axis=1)
    cell_rows, cell_columns = row_count - 1, column_count - 1
    cell_row = np.repeat(np.arange(cell_rows), cell_columns)
    cell_column = np.tile(np.arange(cell_columns), cell_rows)
    corner = cell_row * column_count + cell_column
    faces = np.stack((corner, corner + 1, corner + column_count + 1, corner + column_count), axis=1)
    whole = cw.mesh_from("LandWhole", verts, faces, None)

    vertex_normals = np.empty(len(verts) * 3)
    whole.vertices.foreach_get("normal", vertex_normals)
    vertex_normals = vertex_normals.reshape(-1, 3)
    vertex_slope = np.degrees(np.arccos(np.clip(vertex_normals[:, 2], -1.0, 1.0)))
    face_normals = np.empty(len(faces) * 3)
    whole.polygons.foreach_get("normal", face_normals)
    face_slope = np.degrees(np.arccos(np.clip(face_normals.reshape(-1, 3)[:, 2], -1.0, 1.0)))
    bpy.data.meshes.remove(whole)

    # The same paint as the arena's land: grass, wheat, chalk, and where fields may be.
    turn = math.radians(cw.FIELD_TURN)
    u = (x * math.cos(turn) + y * math.sin(turn)) / cw.FIELD_SIZE[0]
    v = (-x * math.sin(turn) + y * math.cos(turn)) / cw.FIELD_SIZE[1]
    field_id = cw._lattice(np.floor(u), np.floor(v), cw.FIELD_SEED)
    hedge = np.minimum(np.minimum(u % 1.0, 1.0 - u % 1.0) * cw.FIELD_SIZE[0], np.minimum(v % 1.0, 1.0 - v % 1.0) * cw.FIELD_SIZE[1])
    farmland = (cw.fbm(x, y, 3800.0, 3, SEED + 55) > -0.2) & (from_coast < -200.0) & (site_distance > 420.0)
    farmland = farmland.ravel() & (vertex_slope < 9.0) & (height.ravel() > 22.0)
    wheat = farmland & ((field_id < cw.FIELD_WHEAT_SHARE) & (hedge > 9.0)).ravel()
    tint = farmland.astype(float)
    loop_vertex = faces.ravel()
    loop_face = np.repeat(np.arange(len(faces)), 4)
    chalk = cw.smoothstep(38.0, 58.0, face_slope)[loop_face]
    chalk = np.maximum(chalk, (verts[loop_vertex, 2] < cw.SEA_LEVEL - 1.0).astype(float))
    green = wheat[loop_vertex].astype(float) * (1.0 - chalk)
    colours = np.stack((1.0 - chalk - green, green, chalk, tint[loop_vertex]), axis=1).reshape(-1, 4, 4)

    shade = cw.terrain_material()
    tiles = []
    tile_of = (cell_row // TILE) * 1000 + cell_column // TILE
    for tile in np.unique(tile_of):
        chosen = tile_of == tile
        name = "Terrain_%02d_%02d" % (tile // 1000, tile % 1000)
        tiles.append(cw.new_object(name, tile_mesh(name, verts, faces[chosen], colours[chosen], vertex_normals), collection, (shade,)))

    ground = {"axis": [round(float(value), 2) for value in rows],
              "columns": [round(float(value), 2) for value in land_columns],
              "west": WEST_EDGE,
              "coast": [round(float(value), 2) for value in coast],
              "lip": lip, "cliff_lean": cw.CLIFF_LEAN,
              "heights": [round(float(value), 1) for value in height[:, :lip + 1].ravel()],
              "airfields": airfields, "villages": villages, "towns": towns, "landmarks": landmarks}
    land_heights = height[from_coast <= 0.0]
    print("Land: %d vertices, %d faces in %d tiles; %.0f km north to south, %.0f to %.0f km west to east; %.0f to %.0f m high" % (
        len(verts), len(faces), len(tiles), NORTH_SOUTH / 1000.0, (coast.min() - WEST_EDGE) / 1000.0, (coast.max() - WEST_EDGE) / 1000.0,
        land_heights.min(), land_heights.max()))
    return tiles, ground


def main():
    made = cw.reset_collections()
    world = made["Coast_World"]
    tiles, ground = build_land(world)
    tarmac, paint = cw.material("Runway", (0.33, 0.35, 0.38), 0.85), cw.material("RunwayPaint", (0.93, 0.93, 0.88), 0.7)
    for name, centre, heading in AIRFIELDS:
        elevation = ground["airfields"][name]["elevation"]
        cw.build_airfield(name, centre, heading, elevation, world, tarmac, paint)
        print("Airfield %-12s at (%6.0f, %6.0f), %5.1f m up, runway heading %3.0f" % (name, centre[0], centre[1], elevation, heading))
    for town in ground["towns"]:
        print("Town     %-16s at (%6.0f, %6.0f), %5.1f m up, %s" % (town["name"], town["x"], town["y"], town["elevation"], town["kind"]))
    for mark in ground["landmarks"]:
        print("Landmark %-26s at (%6.0f, %6.0f), %5.1f m up, %s" % (mark["name"], mark["x"], mark["y"], mark["elevation"], mark["kind"]))
    for village in ground["villages"]:
        print("Village  %-16s at (%6.0f, %6.0f), %5.1f m up" % (village["name"], village["x"], village["y"], village["elevation"]))
    cw.EXPORT_DIR = EXPORT_DIR
    cw.export_glb(tiles + [obj for obj in world.objects if obj not in tiles], "world_terrain.glb")
    with open(os.path.join(EXPORT_DIR, "world_ground.json"), "w") as out:
        json.dump(ground, out, separators=(",", ":"))
    print("Wrote world_ground.json (%.1f MB)" % (os.path.getsize(os.path.join(EXPORT_DIR, "world_ground.json")) / 1048576.0))


if __name__ == "__main__":
    main()
