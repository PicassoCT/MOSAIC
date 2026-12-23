"""MESA_GL_VERSION_OVERRIDE=3.3COMPAT bash run.sh -- python3 tests/radiance_visibility_gpu.py

Compare the production camera-local shaders, including packed lamp provenance,
with and without cached visibility. Requires Mesa EGL, ModernGL and NumPy.
Pass --benchmark for GPU timer queries on a synthetic, stationary patch.
"""
import argparse
from pathlib import Path

import moderngl as gl
import numpy as np

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--benchmark", action="store_true")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1] / "luaui/widgets_mosaic/shaders/radiancecascade"
ctx = gl.create_standalone_context(backend="egl", require=330)
world, span = (12288, 8192), 2048
vertex = """#version 150 compatibility
void main() {
    vec2 uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);
    gl_TexCoord[0]=vec4(uv,0,1);
    gl_Position=vec4(2*uv-1,0,1);
}"""
defines = """#define BASE_PROBES 128
#define MAX_TRACE_STEPS 256
#define CASCADE_COUNT 4
#define HEIGHT_AWARE 1
"""


def program(name, cached):
    source = (root / name).read_text().replace("// LIGHT_PAIR_HELPERS", (root / "light_pair.glsl").read_text())
    header = defines + ("#define CACHE_VISIBILITY 1\n" if cached else "")
    source = source.replace("\n", "\n" + header, 1)
    p = ctx.program(vertex_shader=vertex, fragment_shader=source)
    p["worldSize"], p["mapSize"] = world, (span, span)
    p["occupancyTex"], p["anchorTex"], p["anchorsActive"] = 1, 6, 1
    if name == "propagate.frag":
        p["emissionTex"], p["parentTex"], p["parentSourceTex"] = 0, 2, 5
        p["coarseEmissionTex"], p["coarseOccupancyTex"] = 3, 4
        p["localField"], p["baseInterval"] = 1, 2 * min(world) / 1024
    else:
        p["cascadeTex"], p["emissionTex"], p["cascadeSourceTex"] = 0, 2, 3
        p["intensity"] = 1.0
    if cached:
        p["visibilityTex"] = 7
    return p, ctx.vertex_array(p, [])


def texture(size, dtype, channels=4):
    tex = ctx.texture((size, size), channels, dtype=dtype)
    tex.filter = gl.NEAREST, gl.NEAREST
    tex.repeat_x = tex.repeat_y = False
    return tex


propagate = [program("propagate.frag", cached) for cached in (False, True)]
resolve = [program("resolve.frag", cached) for cached in (False, True)]
emission, coarse, anchors = [texture(1024, "f2") for _ in range(3)]
occupancy, coarse_occupancy = [texture(512, "f1") for _ in range(2)]
levels = (0, 1, 2, 4)  # 4 is the resolve. C3 has no parent.
sizes = (256, 256, 256, 256, 512)
lights = [texture(size, "f2") for size in sizes]
sources = [texture(size, "f4") for size in sizes]
normal = [ctx.framebuffer([a, b]) for a, b in zip(lights, sources)]
flags = [{i: texture(sizes[i], "f2", 1 if i == 4 else 4) for i in levels} for _ in range(2)]
targets = [{i: ctx.framebuffer([lights[i], sources[i], bank[i]]) for i in levels} for bank in flags]


def draw(origin, side=None, valid=False):
    emission.use(0)
    occupancy.use(1)
    coarse.use(3)
    coarse_occupancy.use(4)
    anchors.use(6)
    for i in (3, 2, 1, 0, 4):
        cached = side is not None and i in levels
        if i == 4:
            p, vao = resolve[cached]
            lights[0].use(0)
            emission.use(2)
            sources[0].use(3)
        else:
            p, vao = propagate[cached]
            p["cascadeIndex"], p["hasParent"] = i, int(i < 3)
            (lights[i + 1] if i < 3 else emission).use(2)
            (sources[i + 1] if i < 3 else emission).use(5)
        p["domainOrigin"] = origin
        if cached:
            flags[1 - side][i].use(7)
            p["visibilityValid"] = int(valid)
            target = targets[side][i]
        else:
            target = normal[i]
        target.use()
        vao.render(vertices=3)


def solve(origin, side=None, valid=False):
    draw(origin, side, valid)
    data = [tex.read() for tex in lights + sources]
    assert ctx.error == "GL_NO_ERROR"
    return data


def read_flags(side):
    for i, tex in flags[side].items():
        # R16F / RGBA16F store integral byte values directly.
        values = np.frombuffer(tex.read(), np.float16)
        data = values.astype(np.uint8)
        assert np.array_equal(data, values), ("non-byte visibility data", i)
        if i == 4:
            yield data & 15, data >> 4
        else:
            # Low/high known bytes, then low/high open bytes.
            yield data.view("<u2").reshape(-1, 2).T


def move_lamps(phase):
    rng = np.random.default_rng(16)
    image = np.zeros((1024, 1024, 4), np.float16)
    offsets = np.zeros_like(image)
    for x, y in rng.integers(0, 1000, size=(350, 2)):
        if x % 2:
            x += phase * 7
        image[y:y+9, x:x+9] = (*rng.uniform(0.2, 2.4, 3), 0.02)
        offsets[y:y+9, x:x+9] = (1, rng.uniform(1, 120), -1, 1)
    emission.write(image)
    anchors.write(offsets)


local = np.zeros((512, 512, 4), np.uint8)
local[100:390, 133:142, 0] = 255
outside = np.zeros_like(local)
remote = np.zeros((1024, 1024, 4), np.float16)
# Patch ends at world X=5120. A coarse wall at X=5136 can occlude the strip at X=5184.
remote[256:512, 432:445] = (1, 2, 0.5, 0.03)
coarse.write(remote)
previous = last = unobstructed = None
for frame, phase in enumerate((0, 1, 1, 2, 2, 2, 2, 3)):
    side, warm = frame % 2, frame in (1, 3, 7)
    origin = (3072, 2048) if frame < 6 else (0, 0)
    if frame == 2:
        local[30:470, 240:248, 0] = 255
    if frame in (4, 5):
        outside[128:256, 214:216, 0] = 255 if frame == 4 else 0
    occupancy.write(local)
    coarse_occupancy.write(outside)
    move_lamps(phase)
    if not warm:
        # A reset must ignore a previous bank that claims every path is closed.
        for i, tex in flags[1 - side].items():
            closed = [15] if i == 4 else [255, 255, 0, 0]
            tex.write(np.array(closed, np.float16).tobytes() * sizes[i]**2)
    reference = solve(origin)
    result = solve(origin, side, warm)
    for index, (expected, actual) in enumerate(zip(reference, result)):
        assert expected == actual, ("radiance or lamp record mismatch", frame, index)
    assert np.any(np.frombuffer(result[9], np.float32)[3::4] < 0), "missing paired lamps"
    if frame:
        assert result[4] != last, ("fixture had no visible effect", frame)
    if frame == 3:
        unobstructed = result[4]
    if frame == 5:
        assert result[4] == unobstructed, "removing the coarse wall left stale lighting"
    current = list(read_flags(side))
    for i, (known, opened) in enumerate(current):
        assert np.any(opened) and np.any(known & ~opened), ("missing open or blocked paths", frame, i)
        assert not np.any(opened & ~known), ("unknown path marked open", frame, i)
        if warm:
            old_known, old_open = previous[i]
            assert np.array_equal(old_known & known, old_known), ("lost known paths", frame, i)
            assert np.array_equal(old_known & opened, old_open), ("visibility changed", frame, i)
    previous, last = current, result[4]

print("PASS", ctx.info["GL_RENDERER"], "8 frames × 10 byte-identical targets, visibility flags and resets")
if args.benchmark:
    # Keep uploads, readbacks and shader compilation outside each timed interval.
    # Prime one bank with the preceding lamp positions before every comparison.
    origin = (3072, 2048)
    modes = {"uncached": (None, False), "cold": (1, False), "warm": (1, True)}
    timings = {name: [] for name in modes}
    for iteration in range(12):
        move_lamps(iteration % 3)
        draw(origin, 0, False)
        move_lamps(iteration % 3 + 1)
        order = list(modes)
        start = iteration % len(order)
        for name in order[start:] + order[:start]:
            timer = ctx.query(time=True)
            with timer:
                draw(origin, *modes[name])
            elapsed = timer.elapsed
            assert 0 < elapsed < 0xFFFFFFFF, "OpenGL timer query unavailable or overflowed"
            timings[name].append(elapsed / 1e6)
    assert ctx.error == "GL_NO_ERROR"
    print("Synthetic local propagation + resolve, median milliseconds over 12 draws per mode")
    for name, samples in timings.items():
        print(f"{name} {np.median(samples):.3f} ms")
ctx.release()
