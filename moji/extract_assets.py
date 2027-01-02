#!/usr/bin/env python3
"""Studioで編集した .rbxlx から、WorkspaceのアセットとLighting効果を
XML断片（assets_fragment.xml / lighting_fragment.xml）に抽出する。

達也がPCの D:\\document\\roblox に新しいファイルをためていき、
「統合して」と言われたら最新ファイルでこれを実行して取り込む想定。
スクリプト類・Camera・SpawnLocation は取り込まない（安全のため）。
地面（FallbackGround等）とSpawnLocationは build 側テンプレートが持つ。

使い方: python3 extract_assets.py <入力.rbxlxのパス>
"""
import copy
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent

# Workspace直下で取り込まないもの（buildテンプレートが生成する／不要）
SKIP_TOP = {"Camera", "Terrain", "FallbackGround",
            "FallbackAlphabetGround", "SpawnLocation"}
# どこにあっても取り込まないクラス
DROP_CLASSES = {"Script", "LocalScript", "ModuleScript", "Camera",
                "SpawnLocation", "Lighting"}
# Studioのメタデータ・物理キャッシュ。Roblox側で再生成されるので落として軽くする
DROP_PROPS = {
    "HistoryId", "UniqueId", "Capabilities", "DefinesCapabilities",
    "Tags", "AttributesSerialize", "SerializedOverrides", "SourceAssetId",
    "UnscaledVolInertiaDiags", "UnscaledVolInertiaOffDiags", "UnscaledCofm",
    "Velocity", "RotVelocity", "WorldPivotData", "SlimNormalizationData",
    "AeroMeshData", "ModelMeshData", "SlimHash", "ExplorerIconContent",
    "PhysicalConfigData", "InitialSize",
}
# 既定値のときだけ落とすプロパティ（値が既定と違うものは残す）
DEFAULT_PROPS = {
    "CustomPhysicalProperties": "false",
    "CollisionGroup": "Default",
    "MaterialVariantSerialized": "",
    "TextureContent": "",
    "EnableFluidForces": "true",
    "AudioCanCollide": "true",
    "BackSurfaceInput": "0", "BottomSurfaceInput": "0",
    "FrontSurfaceInput": "0", "LeftSurfaceInput": "0",
    "RightSurfaceInput": "0", "TopSurfaceInput": "0",
    "BackParamA": "-0.5", "BottomParamA": "-0.5", "FrontParamA": "-0.5",
    "LeftParamA": "-0.5", "RightParamA": "-0.5", "TopParamA": "-0.5",
    "BackParamB": "0.5", "BottomParamB": "0.5", "FrontParamB": "0.5",
    "LeftParamB": "0.5", "RightParamB": "0.5", "TopParamB": "0.5",
    "CollisionGroupId": "0", "RootPriority": "0", "Locked": "false",
    "Massless": "false", "Reflectance": "0",
}
IDENTITY = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]


def is_identity_cframe(prop):
    try:
        vals = [float(e.text) for e in prop]
    except (TypeError, ValueError):
        return False
    return len(vals) == 12 and all(abs(a - b) < 1e-6
                                   for a, b in zip(vals, IDENTITY))


def is_zero_vec(prop):
    try:
        return all(abs(float(e.text)) < 1e-9 for e in prop)
    except (TypeError, ValueError):
        return False


def item_name(item):
    props = item.find("Properties")
    if props is not None:
        for ch in props:
            if ch.get("name") == "Name":
                return ch.text or ""
    return ""


def clean(item, dropped):
    """不要クラス・不要プロパティを再帰的に取り除く。"""
    for child in list(item):
        if child.tag == "Item":
            if child.get("class") in DROP_CLASSES:
                dropped[child.get("class")] = dropped.get(child.get("class"), 0) + 1
                item.remove(child)
            else:
                clean(child, dropped)
        elif child.tag == "Properties":
            for prop in list(child):
                name = prop.get("name")
                text = "".join(prop.itertext()).strip()
                if name in DROP_PROPS:
                    child.remove(prop)
                elif name in DEFAULT_PROPS and text == DEFAULT_PROPS[name]:
                    child.remove(prop)
                elif name in ("PivotOffset", "JointOffset", "ModelMeshCFrame") \
                        and is_identity_cframe(prop):
                    child.remove(prop)
                elif name == "ModelMeshSize" and is_zero_vec(prop):
                    child.remove(prop)


def renumber(items, start=10000):
    """referentを振り直し、Ref参照も追従させる（テンプレートと衝突させない）。"""
    mapping = {}
    n = start
    for top in items:
        for item in top.iter("Item"):
            old = item.get("referent")
            new = f"RBX{n}"
            n += 1
            if old:
                mapping[old] = new
            item.set("referent", new)
    for top in items:
        for ref in top.iter("Ref"):
            if ref.text in mapping:
                ref.text = mapping[ref.text]
    return n - start


def main():
    src = Path(sys.argv[1])
    root = ET.parse(src).getroot()
    workspace = next(c for c in root if c.get("class") == "Workspace")
    dropped = {}
    assets = []
    for child in workspace:
        if child.tag != "Item":
            continue
        if item_name(child) in SKIP_TOP or child.get("class") in DROP_CLASSES:
            continue
        item = copy.deepcopy(child)
        clean(item, dropped)
        assets.append(item)
    lighting = []
    for service in root:
        if service.get("class") == "Lighting":
            for child in service:
                if child.tag == "Item":
                    item = copy.deepcopy(child)
                    clean(item, dropped)
                    lighting.append(item)
    # v16: アセット素材（木・岩・滝などのテンプレート）が
    # ServerStorage 直下に置かれるようになった。落とすと自動配置の
    # 素材が消えるので、ServerStorage の中身も断片として取り込む。
    server_storage = []
    for service in root:
        if service.get("class") == "ServerStorage":
            for child in service:
                if child.tag != "Item":
                    continue
                if child.get("class") in DROP_CLASSES:
                    continue
                item = copy.deepcopy(child)
                clean(item, dropped)
                server_storage.append(item)
    count = renumber(assets + lighting + server_storage)
    for top in assets + lighting + server_storage:  # 空白だけのテキストを落として軽くする
        for el in top.iter():
            if el.text and el.text.strip() == "":
                el.text = None
            if el.tail and el.tail.strip() == "":
                el.tail = None
    assets_xml = "".join(
        ET.tostring(a, encoding="unicode") + "\n" for a in assets)
    lighting_xml = "".join(
        ET.tostring(a, encoding="unicode") + "\n" for a in lighting)
    server_storage_xml = "".join(
        ET.tostring(a, encoding="unicode") + "\n" for a in server_storage)
    assert "Script" not in assets_xml.replace("ImportedAssets", "")
    assert "Script" not in server_storage_xml.replace("ImportedAssets", "")
    (HERE / "assets_fragment.xml").write_text(assets_xml, encoding="utf-8")
    (HERE / "lighting_fragment.xml").write_text(lighting_xml, encoding="utf-8")
    (HERE / "server_storage_fragment.xml").write_text(
        server_storage_xml, encoding="utf-8")
    print(f"assets: {[item_name(a) for a in assets]}")
    print(f"lighting: {[item_name(a) for a in lighting]}")
    print(f"server_storage: {len(server_storage)} top items")
    print(f"items: {count}, dropped: {dropped}")
    print(f"assets_fragment.xml: {len(assets_xml.encode())} bytes")
    print(f"lighting_fragment.xml: {len(lighting_xml.encode())} bytes")
    print(f"server_storage_fragment.xml: "
          f"{len(server_storage_xml.encode())} bytes")


if __name__ == "__main__":
    main()
