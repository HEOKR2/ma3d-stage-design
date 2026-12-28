import struct

def chunk(cid, payload):
    return struct.pack('<HI', cid, 6 + len(payload)) + payload

def cstr(s):
    return s.encode() + b'\x00'

materials = {
    'stage': (60, 60, 66), 'drum': (90, 90, 96), 'truss': (170, 170, 180),
    'wash': (255, 180, 60), 'moving': (255, 80, 160), 'side': (80, 140, 255),
    'seat': (120, 40, 50), 'person': (240, 220, 200),
}
objects = []  # (name, material, cx,cy,cz, sx,sy,sz)  meters, z up

def box(name, mat, cx, cy, cz, sx, sy, sz):
    objects.append((name, mat, cx, cy, cz, sx, sy, sz))

box('Stage', 'stage', 0, 0, 0.3, 8, 5, 0.6)
box('DrumRiser', 'drum', 0, 1.6, 0.7, 3, 2, 0.2)
# truss: front/back horizontal + 4 posts
box('TrussFront', 'truss', 0, -2.0, 4.5, 8.4, 0.3, 0.3)
box('TrussBack', 'truss', 0, 2.3, 4.5, 8.4, 0.3, 0.3)
for i, (x, y) in enumerate([(-4.2, -2.0), (4.2, -2.0), (-4.2, 2.3), (4.2, 2.3)]):
    box(f'Post{i+1}', 'truss', x, y, 2.25, 0.3, 0.3, 4.5)
box('TrussSideL', 'truss', -4.2, 0.15, 4.5, 0.3, 4.6, 0.3)
box('TrussSideR', 'truss', 4.2, 0.15, 4.5, 0.3, 4.6, 0.3)
# fixtures
for i in range(6):
    x = -3.5 + i * 1.4
    box(f'WashF{i+1}', 'wash', x, -2.0, 4.15, 0.35, 0.35, 0.4)
    box(f'MovingB{i+1}', 'moving', x, 2.3, 4.15, 0.35, 0.35, 0.4)
for i, (x, y) in enumerate([(-4.2, -1.0), (-4.2, 1.5), (4.2, -1.0), (4.2, 1.5)]):
    box(f'SideS{i+1}', 'side', x, y, 3.0, 0.35, 0.35, 0.4)
# performers (simple blocks)
box('Singer', 'person', 0, -1.2, 1.45, 0.45, 0.35, 1.7)
box('Guitar', 'person', -2.2, -1.0, 1.45, 0.45, 0.35, 1.7)
box('Bass', 'person', 2.2, -1.0, 1.45, 0.45, 0.35, 1.7)
box('Drums', 'drum', 0, 1.6, 1.15, 1.6, 0.9, 0.7)
# audience 6x8
for r in range(6):
    for c in range(8):
        box(f'Seat{r*8+c+1}', 'seat', -3.5 + c * 1.0, -4.0 - r * 0.65, 0.45, 0.55, 0.5, 0.9)

def mat_chunk(name, rgb):
    name_c = chunk(0xA000, cstr(name))
    color = chunk(0x0011, bytes(rgb))
    diffuse = chunk(0xA020, color)
    return chunk(0xAFFF, name_c + diffuse)

def box_mesh(name, mat, cx, cy, cz, sx, sy, sz):
    x0, x1 = cx - sx/2, cx + sx/2
    y0, y1 = cy - sy/2, cy + sy/2
    z0, z1 = cz - sz/2, cz + sz/2
    v = [(x0,y0,z0),(x1,y0,z0),(x1,y1,z0),(x0,y1,z0),
         (x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)]
    f = [(0,1,2),(0,2,3),(4,6,5),(4,7,6),(0,4,5),(0,5,1),
         (1,5,6),(1,6,2),(2,6,7),(2,7,3),(3,7,4),(3,4,0)]
    verts = struct.pack('<H', len(v)) + b''.join(struct.pack('<fff', *p) for p in v)
    faces = struct.pack('<H', len(f)) + b''.join(struct.pack('<HHHH', a, b, c, 0) for a, b, c in f)
    mat_assign = chunk(0x4130, cstr(mat) + struct.pack('<H', len(f)) + b''.join(struct.pack('<H', i) for i in range(len(f))))
    mesh = chunk(0x4100, chunk(0x4110, verts) + chunk(0x4120, faces + mat_assign))
    return chunk(0x4000, cstr(name[:10]) + mesh)

editor = b''.join(mat_chunk(n, c) for n, c in materials.items())
editor += b''.join(box_mesh(*o) for o in objects)
data = chunk(0x4D4D, chunk(0x3D3D, editor))
open('stage-design.3ds', 'wb').write(data)
print(len(objects), 'objects', len(data), 'bytes')
