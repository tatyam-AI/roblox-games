#!/usr/bin/env python3
"""test.rbxl（達也がStudioで置いた無料アセット）から、使うモデルだけを
.rbxlx のXML断片（assets_fragment.xml）に変換する。
スクリプト類は一切取り込まない。UnionOperationはCSGデータを持ち込まず
同じ大きさ・色のPart＋Textureに置き換える。
使い方: python3 convert_assets.py <test.rbxlのパス>
"""
import collections, math, struct, sys
from pathlib import Path
from xml.sax.saxutils import escape

sys.path.insert(0, "/tmp/rbxl/pylib")
import zstandard  # noqa: E402

HERE = Path(__file__).resolve().parent
OUT = HERE / "assets_fragment.xml"

ROT_IDS = {
    0x02: (0, 0, 0), 0x03: (90, 0, 0), 0x05: (0, 180, 180),
    0x06: (-90, 0, 0), 0x07: (0, 180, 90), 0x09: (0, 90, 90),
    0x0a: (0, 0, 90), 0x0c: (0, -90, 90), 0x0d: (-90, -90, 0),
    0x0e: (0, -90, 0), 0x10: (90, -90, 0), 0x11: (0, 90, 180),
    0x14: (0, 180, 0), 0x15: (-90, -180, 0), 0x17: (0, 0, 180),
    0x18: (90, 180, 0), 0x19: (0, 0, -90), 0x1b: (0, -90, -90),
    0x1c: (0, -180, -90), 0x1e: (0, 90, -90), 0x1f: (90, 90, 0),
    0x20: (0, 90, 0), 0x22: (-90, 90, 0), 0x23: (0, -90, 180),
}

def mat_mul(a, b):
    return tuple(sum(a[i*3+k]*b[k*3+j] for k in range(3))
                 for i in range(3) for j in range(3))

def rot_x(d):
    r = math.radians(d); c, s = round(math.cos(r), 6), round(math.sin(r), 6)
    return (1, 0, 0, 0, c, -s, 0, s, c)

def rot_y(d):
    r = math.radians(d); c, s = round(math.cos(r), 6), round(math.sin(r), 6)
    return (c, 0, s, 0, 1, 0, -s, 0, c)

def rot_z(d):
    r = math.radians(d); c, s = round(math.cos(r), 6), round(math.sin(r), 6)
    return (c, -s, 0, s, c, 0, 0, 0, 1)

def angles_matrix(x, y, z):  # Y -> X -> Z の順に適用
    return mat_mul(rot_y(y), mat_mul(rot_x(x), rot_z(z)))

# ---------- .rbxl 解析 ----------
def parse(path):
    data = Path(path).read_bytes()
    assert data[:8] == b"<roblox!"
    off = 32
    classes, instances, props, parents = {}, {}, {}, {}
    def read_str(buf, o):
        n, = struct.unpack_from("<I", buf, o)
        return buf[o+4:o+4+n].decode("utf-8", "replace"), o+4+n
    def referents(buf, o, count):
        raw = buf[o:o+4*count]; vals = []
        for i in range(count):
            b = bytes(raw[j*count+i] for j in range(4))
            u = struct.unpack(">I", b)[0]
            vals.append((u >> 1) ^ -(u & 1))
        out, acc = [], 0
        for v in vals:
            acc += v; out.append(acc)
        return out, o+4*count
    while off < len(data):
        name = data[off:off+4].decode("latin1"); off += 4
        clen, ulen, _ = struct.unpack_from("<III", data, off); off += 12
        if clen == 0:
            chunk = data[off:off+ulen]; off += ulen
        else:
            body = data[off:off+clen]; off += clen
            if body[:4] == b"\x28\xb5\x2f\xfd":
                chunk = zstandard.ZstdDecompressor().decompress(
                    body, max_output_size=ulen)
            else:
                import lz4.block
                chunk = lz4.block.decompress(body, uncompressed_size=ulen)
        if name == "INST":
            o = 0
            cid, = struct.unpack_from("<i", chunk, o); o += 4
            cname, o = read_str(chunk, o)
            o += 1
            count, = struct.unpack_from("<i", chunk, o); o += 4
            refs, o = referents(chunk, o, count)
            classes[cid] = (cname, refs)
            for r in refs:
                instances[r] = cname
        elif name == "PROP":
            o = 0
            cid, = struct.unpack_from("<i", chunk, o); o += 4
            pname, o = read_str(chunk, o)
            props[(cid, pname)] = (chunk[o], chunk[o+1:])
        elif name == "PRNT":
            o = 1
            count, = struct.unpack_from("<i", chunk, o); o += 4
            children, o = referents(chunk, o, count)
            pars, o = referents(chunk, o, count)
            parents.update(zip(children, pars))
        elif name.startswith("END"):
            break
    return classes, instances, props, parents

CLASSES, INSTANCES, PROPS, PARENTS = parse(sys.argv[1])
CID = {v[0]: k for k, v in CLASSES.items()}
CHILDREN = collections.defaultdict(list)
for c, p in PARENTS.items():
    CHILDREN[p].append(c)

def interleave(raw, count):
    return [bytes(raw[j*count+i] for j in range(4)) for i in range(count)]

def dec_floats(raw, count):
    out = []
    for b in interleave(raw, count):
        u = struct.unpack(">I", b)[0]
        u = ((u >> 1) | ((u & 1) << 31)) & 0xffffffff
        out.append(struct.unpack(">f", struct.pack(">I", u))[0])
    return out

def dec_ints(raw, count, zigzag=False):
    out = []
    for b in interleave(raw, count):
        u = struct.unpack(">I", b)[0]
        out.append(((u >> 1) ^ -(u & 1)) if zigzag else u)
    return out

_cache = {}
def prop_values(cname, pname):
    if (cname, pname) in _cache:
        return _cache[(cname, pname)]
    cid = CID[cname]
    refs = CLASSES[cid][1]
    count = len(refs)
    entry = PROPS.get((cid, pname))
    if entry is None:
        _cache[(cname, pname)] = {}
        return {}
    ptype, raw = entry
    vals = None
    if ptype == 1:
        vals, o = [], 0
        for _ in range(count):
            n, = struct.unpack_from("<I", raw, o); o += 4
            vals.append(raw[o:o+n].decode("utf-8", "replace")); o += n
    elif ptype == 2:
        vals = [b != 0 for b in raw[:count]]
    elif ptype == 3:
        vals = dec_ints(raw, count, zigzag=True)
    elif ptype == 4:
        vals = dec_floats(raw, count)
    elif ptype in (12, 14):
        comps = [dec_floats(raw[i*4*count:(i+1)*4*count], count)
                 for i in range(3)]
        vals = list(zip(*comps))
    elif ptype == 13:
        comps = [dec_floats(raw[i*4*count:(i+1)*4*count], count)
                 for i in range(2)]
        vals = list(zip(*comps))
    elif ptype == 16:
        o, rots = 0, []
        for _ in range(count):
            rid = raw[o]; o += 1
            if rid == 0:
                rots.append(struct.unpack_from("<9f", raw, o)); o += 36
            else:
                rots.append(angles_matrix(*ROT_IDS[rid]))
        comps = []
        for i in range(3):
            comps.append(dec_floats(raw[o+i*4*count:o+(i+1)*4*count], count))
        vals = list(zip(zip(*comps), rots))
    elif ptype == 18:
        vals = dec_ints(raw, count)
    elif ptype == 26:
        vals = [(raw[i], raw[count+i], raw[2*count+i]) for i in range(count)]
    elif ptype == 34:
        types = dec_ints(raw[:4*count], count)
        o = 4*count
        nuri, = struct.unpack_from("<I", raw, o); o += 4
        uris = []
        for _ in range(nuri):
            n, = struct.unpack_from("<I", raw, o); o += 4
            uris.append(raw[o:o+n].decode()); o += n
        vals, ui = [], 0
        for t in types:
            if t == 2:
                vals.append(uris[ui]); ui += 1
            else:
                vals.append(None)
    else:
        vals = [None] * count
    result = dict(zip(refs, vals))
    _cache[(cname, pname)] = result
    return result

def get(ref, pname, default=None):
    return prop_values(INSTANCES[ref], pname).get(ref, default)

NAMES = {}
for cname in list(CID):
    NAMES.update(prop_values(cname, "Name"))

def descendants(ref):
    out, stack = [], [ref]
    while stack:
        x = stack.pop(); out.append(x); stack.extend(CHILDREN[x])
    return out

PART_CLASSES = ("Part", "MeshPart", "UnionOperation", "WedgePart", "Seat")
def bbox(ref):
    # 回転を考慮したAABB。丸太のように長軸が回転している部品は、
    # sizeをそのまま軸に当てると大きさを大きく誤る（ログハウスで
    # 実際は30x22x40なのに66x46x40と誤認し、縮小しすぎて
    # 小さく出ていた。2026-12-28 達也「ログハウスがうまくでてない」）。
    mins = [float("inf")] * 3
    maxs = [-float("inf")] * 3
    nparts = 0
    for r in descendants(ref):
        if INSTANCES[r] in PART_CLASSES:
            pos, rot = get(r, "CFrame")
            size = get(r, "size")
            ext = [sum(abs(rot[i*3+j]) * size[j] / 2 for j in range(3))
                   for i in range(3)]
            for i in range(3):
                mins[i] = min(mins[i], pos[i] - ext[i])
                maxs[i] = max(maxs[i], pos[i] + ext[i])
            nparts += 1
    return mins, maxs, nparts

# ---------- XML生成 ----------
ref_counter = [1000]
stats = collections.Counter()

def fmt(v):
    return f"{v:.4f}".rstrip("0").rstrip(".") if isinstance(v, float) else str(v)

def vec3_xml(name, v):
    return (f'<Vector3 name="{name}"><X>{fmt(v[0])}</X>'
            f'<Y>{fmt(v[1])}</Y><Z>{fmt(v[2])}</Z></Vector3>')

def color_xml(name, rgb):
    r, g, b = (c/255 if c > 1 else c for c in rgb)
    return (f'<Color3 name="{name}"><R>{fmt(r)}</R>'
            f'<G>{fmt(g)}</G><B>{fmt(b)}</B></Color3>')

class Transform:
    def __init__(self, src_center, ground_y, scale, rot_y_deg, target):
        self.c = src_center; self.gy = ground_y
        self.s = scale; self.ry = rot_y_deg; self.t = target
        self.rmat = rot_y(rot_y_deg)
    def point(self, p):
        v = ((p[0]-self.c[0])*self.s, (p[1]-self.gy)*self.s,
             (p[2]-self.c[1])*self.s)
        r = self.rmat
        return (self.t[0] + r[0]*v[0] + r[2]*v[2], v[1],
                self.t[1] + r[6]*v[0] + r[8]*v[2])
    def rotation(self, m):
        return mat_mul(self.rmat, m)

SKIP_CLASSES = {"Script", "LocalScript", "ModuleScript", "ParticleEmitter",
                "SurfaceAppearance", "Humanoid", "Seat"}

def subtract_box(seg, cut):
    """seg=(lo,hi) から cut=(lo,hi) を引いた残りの箱リストを返す。"""
    lo, hi = seg
    clo, chi = cut
    if any(hi[i] <= clo[i] or lo[i] >= chi[i] for i in range(3)):
        return [seg]
    pieces = []
    cur_lo, cur_hi = list(lo), list(hi)
    for axis in range(3):
        if cur_lo[axis] < clo[axis]:
            piece_hi = list(cur_hi); piece_hi[axis] = clo[axis]
            pieces.append((tuple(cur_lo), tuple(piece_hi)))
            cur_lo[axis] = clo[axis]
        if cur_hi[axis] > chi[axis]:
            piece_lo = list(cur_lo); piece_lo[axis] = chi[axis]
            pieces.append((tuple(piece_lo), tuple(cur_hi)))
            cur_hi[axis] = chi[axis]
    return pieces

def cut_segments(pos, rot, size, cuts):
    """部品のAABBから開口部(cuts)を引いた断片リスト。
    軸に平行な部品だけ対象。斜めの部品（屋根など）はNoneを返して
    そのまま出す。断片は (中心, ローカルsize) のリスト。"""
    if not cuts:
        return None
    if any(abs(abs(v) - 1) > 0.01 and abs(v) > 0.01 for v in rot):
        return None  # 斜めの部品は切らない
    ext = [sum(abs(rot[i*3+j]) * size[j] / 2 for j in range(3))
           for i in range(3)]
    lo = tuple(pos[i] - ext[i] for i in range(3))
    hi = tuple(pos[i] + ext[i] for i in range(3))
    segs = [(lo, hi)]
    for cut in cuts:
        segs = [p for seg in segs for p in subtract_box(seg, cut)]
    segs = [s for s in segs
            if all(s[1][i] - s[0][i] >= 0.05 for i in range(3))]
    if len(segs) == 1 and segs[0] == (lo, hi):
        return None  # 開口部と重なっていない
    # ローカル軸jが向くワールド軸を求めて、断片sizeをローカルに戻す
    axis_of = []
    for j in range(3):
        axis_of.append(max(range(3), key=lambda i: abs(rot[i*3+j])))
    out = []
    for slo, shi in segs:
        center = tuple((slo[i] + shi[i]) / 2 for i in range(3))
        local_size = tuple(shi[axis_of[j]] - slo[axis_of[j]]
                           for j in range(3))
        out.append((center, local_size))
    return out

def emit(ref, tr, depth, lines, collide_override=None, cuts=None):
    cname = INSTANCES[ref]
    if cname in SKIP_CLASSES:
        stats[f"skip_{cname}"] += 1
        return
    out_class = "Part" if cname == "UnionOperation" else cname
    if cname == "UnionOperation":
        stats["union_to_part"] += 1
    ind = "\t" * depth
    props = [f'<string name="Name">{escape(NAMES.get(ref, cname))}</string>']
    variants = None  # 部品の場合 [(中心, size, 回転), ...]（開口部で切ると複数）
    if cname in PART_CLASSES:
        pos, rot = get(ref, "CFrame")
        size = tuple(s * tr.s for s in get(ref, "size"))
        new_pos = tr.point(pos)
        new_rot = tr.rotation(rot)
        segs = cut_segments(new_pos, new_rot, size, cuts)
        if segs is None:
            variants = [(new_pos, size, new_rot)]
        else:
            stats["cut_parts"] += 1
            stats["cut_segments"] += len(segs)
            variants = [(c, s, new_rot) for c, s in segs]
            if not variants:
                return  # 開口部の中にすっぽり入る部品は消える
        props.append(color_xml("Color", get(ref, "Color3uint8", (255, 255, 255))))
        props.append(f'<token name="Material">{get(ref, "Material", 272)}</token>')
        transparency = get(ref, "Transparency", 0)
        props.append(f'<float name="Transparency">{fmt(transparency)}</float>')
        props.append(f'<float name="Reflectance">{fmt(get(ref, "Reflectance", 0))}</float>')
        collide = get(ref, "CanCollide", True)
        if transparency >= 0.99:
            collide = False
        if collide_override is not None:
            collide = collide_override
        props.append('<bool name="Anchored">true</bool>')
        props.append(f'<bool name="CanCollide">{str(collide).lower()}</bool>')
        props.append(f'<bool name="CanTouch">{str(collide).lower()}</bool>')
        props.append(f'<bool name="CastShadow">'
                     f'{str(get(ref, "CastShadow", True)).lower()}</bool>')
        if cname == "Part":
            props.append(f'<token name="shape">{get(ref, "shape", 1)}</token>')
        if cname == "MeshPart":
            mesh = get(ref, "MeshContent")
            tex = get(ref, "TextureContent")
            if mesh:
                props.append(f'<Content name="MeshId"><url>{escape(mesh)}</url></Content>')
            if tex:
                props.append(f'<Content name="TextureID"><url>{escape(tex)}</url></Content>')
            props.append(f'<bool name="DoubleSided">'
                         f'{str(get(ref, "DoubleSided", False)).lower()}</bool>')
        stats["parts"] += 1
    elif cname in ("SpecialMesh", "CylinderMesh", "BlockMesh"):
        if cname == "SpecialMesh":
            props.append(f'<token name="MeshType">{get(ref, "MeshType", 0)}</token>')
            mesh = get(ref, "MeshContent")
            tex = get(ref, "TextureContent")
            if mesh:
                props.append(f'<Content name="MeshId"><url>{escape(mesh)}</url></Content>')
            if tex:
                props.append(f'<Content name="TextureId"><url>{escape(tex)}</url></Content>')
        scale = get(ref, "Scale", (1, 1, 1))
        props.append(vec3_xml("Scale", scale))
        offset = tuple(v * tr.s for v in get(ref, "Offset", (0, 0, 0)))
        props.append(vec3_xml("Offset", offset))
        vc = get(ref, "VertexColor", (1, 1, 1))
        props.append(color_xml("VertexColor", vc))
    elif cname in ("Texture", "Decal"):
        tex = get(ref, "TextureContent")
        if tex:
            props.append(f'<Content name="Texture"><url>{escape(tex)}</url></Content>')
        props.append(f'<token name="Face">{get(ref, "Face", 0)}</token>')
        if cname == "Texture":
            for p in ("StudsPerTileU", "StudsPerTileV",
                      "OffsetStudsU", "OffsetStudsV"):
                props.append(f'<float name="{p}">'
                             f'{fmt(get(ref, p, 1) * tr.s)}</float>')
        props.append(f'<float name="Transparency">'
                     f'{fmt(get(ref, "Transparency", 0))}</float>')
        col = get(ref, "Color3")
        if col:
            props.append(color_xml("Color3", col))
    elif cname == "PointLight":
        props.append(f'<float name="Brightness">{fmt(get(ref, "Brightness", 1))}</float>')
        props.append(f'<float name="Range">{fmt(get(ref, "Range", 8) * tr.s)}</float>')
        col = get(ref, "Color")
        if col:
            props.append(color_xml("Color", col))
        props.append(f'<bool name="Shadows">'
                     f'{str(get(ref, "Shadows", False)).lower()}</bool>')
    if variants is None:
        variants = [(None, None, None)]
    for vi, (vpos, vsize, vrot) in enumerate(variants):
        ref_counter[0] += 1
        my_ref = ref_counter[0]
        vprops = list(props)
        if vpos is not None:
            cf = "".join(f"<{t}>{fmt(v)}</{t}>" for t, v in zip(
                ("X", "Y", "Z"), vpos))
            cf += "".join(f"<R{i}{j}>{fmt(vrot[i*3+j])}</R{i}{j}>"
                          for i in range(3) for j in range(3))
            vprops[1:1] = [
                f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame>',
                vec3_xml("size", vsize)]
        lines.append(f'{ind}<Item class="{out_class}" referent="RBX{my_ref}">')
        lines.append(f'{ind}\t<Properties>' + "".join(vprops) + "</Properties>")
        if vi == 0:  # 子（メッシュ・ライト等）は最初の断片にだけ付ける
            for child in CHILDREN[ref]:
                emit(child, tr, depth + 1, lines, collide_override, cuts)
        lines.append(f"{ind}</Item>")

def place(ref, target_xz, scale=1.0, rot_y_deg=0, ground_y=None,
          collide_override=None, label="", cuts=None):
    mins, maxs, nparts = bbox(ref)
    center = ((mins[0]+maxs[0])/2, (mins[2]+maxs[2])/2)
    gy = mins[1] if ground_y is None else ground_y
    tr = Transform(center, gy, scale, rot_y_deg, target_xz)
    lines = []
    emit(ref, tr, 2, lines, collide_override, cuts)
    size = [round((maxs[i]-mins[i])*scale, 1) for i in range(3)]
    print(f"place {label or NAMES.get(ref)} ref={ref} parts={nparts} "
          f"-> ({target_xz[0]},{target_xz[1]}) scale={scale} "
          f"rotY={rot_y_deg} size={size}")
    return lines

# ---------- 配置 ----------
# 安全地帯: x=-80〜10、基地 z=-72/-24/24/72（各36x20）、お店は北のはし
# フィールド: x=-80〜1240、z=-110〜110。巣・草むら・丘・門・川・落とし穴を避ける
all_lines = ['\t<Item class="Folder" referent="RBX999">',
             '\t\t<Properties><string name="Name">ImportedAssets</string></Properties>']

# Shop: お店の位置（北のはし）。正面(+x側)を南（基地側）へ向ける。
# 正面の壁（z≈90）は下半分が一枚壁で入れなかったので、西寄りに
# 幅4.5・高さ約4.6の出入口を開ける（2026-12-28 達也「中に入れたりはしないの？」）。
SHOP_DOOR = [((-52, 0.61, 88.5), (-47.5, 5.2, 91.5))]
# bboxの回転対応で中心が3.21ずれる分、targetのzで相殺して
# 従来と同じワールド位置に置く（店員・カウンターの位置合わせ維持）。
all_lines += place(23, (-45, 97.21), scale=1.0, rot_y_deg=90, label="Shop",
                   cuts=SHOP_DOOR)
# ログハウス: 隠し卵の廃屋（中心660,88）の外見として置く
# （2026-12-28 達也「マップの途中に卵が隠してあった小屋みたいのが、
# こういう外見ならいいな」）。元の大きさは30.4x22.4x39.6で、
# 長軸を東西に向けて0.75倍すると約29.7x22.8・高さ16.8となり、
# 元の廃屋（30x24・屋根まで約15）と同程度になる。
# 元の出入口（+z面）を西向き（逃げる方向）にするためrotY=-90。
# 出入口は幅5.5・高さ6.8まで広げる（卵を持って出入りできるように）。
LOG_DOOR = [((643.0, 0.25, 79.8), (648.0, 6.8, 85.3))]
all_lines += place(183, (660, 88), scale=0.75, rot_y_deg=-90,
                   ground_y=1336.6, label="LogHouse", cuts=LOG_DOOR)

# 木（StudNatureStarterのLite版。Editable版は部品数が多すぎるので使わない）
TREES = [
    (3550, (-70, 92), 0.55, "CherryBlossom"),   # 安全地帯・お店の西
    (3568, (240, -96), 0.55, "Oak"),
    (3586, (390, 96), 0.55, "Pine"),
    (3550, (540, -96), 0.55, "CherryBlossom"),
    (3568, (690, 96), 0.55, "Oak"),
    (3586, (840, -96), 0.55, "Pine"),
    (3550, (990, 96), 0.55, "CherryBlossom"),
    (3568, (1140, -96), 0.55, "Oak"),
]
for ref, xz, scale, label in TREES:
    all_lines += place(ref, xz, scale=scale, ground_y=1387.0, label=label)

# 茂み・岩・きのこ・シダ（端に寄せて、ぶつからない飾りにする）
DECOR = [
    (3605, (-72, -96), "BushBerry"), (3631, (-20, 100), "BushPink"),
    (3623, (90, -100), "BushRound"), (3684, (183, 100), "Rock"),
    (3605, (333, -100), "BushBerry"), (3749, (483, -100), "Mushroom"),
    (3631, (633, 100), "BushPink"), (3684, (783, -100), "Rock"),
    (3623, (933, 100), "BushRound"), (3740, (1083, -100), "Fern"),
    (3605, (1215, 96), "BushBerry"), (3749, (-72, 60), "Mushroom"),
]
for ref, xz, label in DECOR:
    all_lines += place(ref, xz, scale=1.0, ground_y=1387.0,
                       collide_override=False, label=label)

# DecorationPackの草（MeshPart）: 安全地帯と端に少しだけ
GRASS = [(410, (-66, -60)), (411, (-14, -100)), (412, (-66, 40)),
         (414, (30, 100)), (418, (240, 100)), (420, (540, 100)),
         (422, (840, 100)), (426, (1140, 100))]
for ref, xz in GRASS:
    all_lines += place(ref, xz, scale=1.6, collide_override=False,
                       label="Grass")

all_lines.append("\t</Item>")
OUT.write_text("\n".join(all_lines) + "\n", encoding="utf-8")
print("stats:", dict(stats))
print("wrote", OUT, OUT.stat().st_size, "bytes")
