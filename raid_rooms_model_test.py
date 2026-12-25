"""Load RaidIcon.DAE and run the room tests in Lua 5.1. Requires Lupa."""
from pathlib import Path
from xml.etree import ElementTree as ET

from lupa.lua51 import LuaRuntime


def fixture(path):
    doc = ET.parse(path)
    ns = {"": "http://www.collada.org/2005/11/COLLADASchema"}
    unit = float(doc.find("asset/unit", ns).get("meter"))
    assert doc.findtext("asset/up_axis", namespaces=ns) == "Y_UP"
    meshes = {}
    for geometry in doc.findall("library_geometries/geometry", ns):
        mesh = geometry.find("mesh", ns)
        source = mesh.find("vertices/input[@semantic='POSITION']", ns).get("source")[1:]
        values = mesh.find(f"source[@id='{source}']/float_array", ns)
        coords = list(map(float, values.text.split()))
        assert len(coords) == int(values.get("count")) and len(coords) % 3 == 0
        meshes[geometry.get("id")] = [coords[i:i+3] for i in range(0, len(coords), 3)]

    pieces = [dict(name="scene", parent="[null]", vertices=[],
                   matrix=[unit,0,0,0, 0,unit,0,0, 0,0,unit,0, 0,0,0,1])]

    def visit(node, parent):
        name = node.get("name")
        raw = list(map(float, node.findtext("matrix", namespaces=ns).split()))
        assert len(raw) == 16
        # COLLADA writes rows, Spring returns columns.
        matrix = [raw[4*r+c] for c in range(4) for r in range(4)]
        binding = node.find("instance_geometry", ns)
        vertices = meshes[binding.get("url")[1:]] if binding is not None else []
        pieces.append(dict(name=name, parent=parent, matrix=matrix, vertices=vertices))
        for child in node.findall("node", ns):
            visit(child, name)

    for node in doc.findall("library_visual_scenes/visual_scene/node", ns):
        visit(node, "scene")
    return pieces


if __name__ == "__main__":
    lua = LuaRuntime()
    lua.globals().RAID_FIXTURE = lua.table_from(fixture(Path("objects3d/RaidIcon.DAE")), recursive=True)
    lua.execute("dofile('tests/raid_rooms_test.lua')")
