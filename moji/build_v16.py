#!/usr/bin/env python3
"""文字を盗め！ v16 の .rbxlx を作る。使い方: python3 build_v16.py
v16はSALと達也がStudioで作った版を統合したもの。アセットは
extract_assets.py で最新 .rbxlx から抽出した assets_fragment.xml を使う。"""
from pathlib import Path
import xml.etree.ElementTree as ET

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "文字を盗め_v16.rbxlx"

# スクリプトSourceの上限（約1MB）を超えるとスクリプトが丸ごと
# 実行されず、地面すら生成されない（2026-12-28に実際に発生）。
# 全スクリプトが上限未満であることをビルド時に保証する。
SCRIPT_LIMIT = 1_000_000

TEMPLATE = """<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">
\t<External>null</External>
\t<External>nil</External>
\t<Item class="Workspace" referent="RBX0">
\t\t<Properties><string name="Name">Workspace</string></Properties>
\t\t<Item class="Part" referent="RBX100">
\t\t\t<Properties>
\t\t\t\t<string name="Name">FallbackGround</string>
\t\t\t\t<bool name="Anchored">true</bool>
\t\t\t\t<Vector3 name="size"><X>1935</X><Y>1</Y><Z>220</Z></Vector3>
\t\t\t\t<CoordinateFrame name="CFrame"><X>887.5</X><Y>-1.6</Y><Z>0</Z><R00>1</R00><R01>0</R01><R02>0</R02><R10>0</R10><R11>1</R11><R12>0</R12><R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>
\t\t\t\t<Color3 name="Color"><R>0.141</R><G>0.475</G><B>0.125</B></Color3>
\t\t\t\t<token name="Material">1552</token>
\t\t\t\t<token name="TopSurface">0</token>
\t\t\t\t<token name="BottomSurface">0</token>
\t\t\t</Properties>
\t\t</Item>
\t\t<Item class="Part" referent="RBX102">
\t\t\t<Properties>
\t\t\t\t<string name="Name">FallbackAlphabetGround</string>
\t\t\t\t<bool name="Anchored">true</bool>
\t\t\t\t<Vector3 name="size"><X>220</X><Y>1</Y><Z>330</Z></Vector3>
\t\t\t\t<CoordinateFrame name="CFrame"><X>90</X><Y>-1.6</Y><Z>-290</Z><R00>1</R00><R01>0</R01><R02>0</R02><R10>0</R10><R11>1</R11><R12>0</R12><R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>
\t\t\t\t<Color3 name="Color"><R>0.529</R><G>0.808</G><B>0.98</B></Color3>
\t\t\t\t<token name="Material">256</token>
\t\t\t\t<token name="TopSurface">0</token>
\t\t\t\t<token name="BottomSurface">0</token>
\t\t\t</Properties>
\t\t</Item>
\t\t<Item class="SpawnLocation" referent="RBX101">
\t\t\t<Properties>
\t\t\t\t<string name="Name">SpawnLocation</string>
\t\t\t\t<bool name="Anchored">true</bool>
\t\t\t\t<bool name="Neutral">true</bool>
\t\t\t\t<Vector3 name="size"><X>8</X><Y>1</Y><Z>8</Z></Vector3>
\t\t\t\t<CoordinateFrame name="CFrame"><X>-35</X><Y>0.6</Y><Z>0</Z><R00>1</R00><R01>0</R01><R02>0</R02><R10>0</R10><R11>1</R11><R12>0</R12><R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>
\t\t\t\t<Color3 name="Color"><R>1</R><G>0.941</G><B>0.784</B></Color3>
\t\t\t\t<token name="Material">256</token>
\t\t\t\t<token name="TopSurface">0</token>
\t\t\t\t<token name="BottomSurface">0</token>
\t\t\t</Properties>
\t\t</Item>
{assets}\t</Item>
\t<Item class="ServerScriptService" referent="RBX1">
\t\t<Properties><string name="Name">ServerScriptService</string></Properties>
\t\t<Item class="Script" referent="RBX2">
\t\t\t<Properties>
\t\t\t\t<string name="Name">MojiServer</string>
\t\t\t\t<ProtectedString name="Source"><![CDATA[{server}]]></ProtectedString>
\t\t\t</Properties>
\t\t</Item>
{glyph_modules}\t</Item>
\t<Item class="StarterPlayer" referent="RBX3">
\t\t<Properties><string name="Name">StarterPlayer</string></Properties>
\t\t<Item class="StarterPlayerScripts" referent="RBX4">
\t\t\t<Properties><string name="Name">StarterPlayerScripts</string></Properties>
\t\t\t<Item class="LocalScript" referent="RBX5">
\t\t\t\t<Properties>
\t\t\t\t\t<string name="Name">MojiClient</string>
\t\t\t\t\t<ProtectedString name="Source"><![CDATA[{client}]]></ProtectedString>
\t\t\t\t</Properties>
\t\t\t</Item>
\t\t</Item>
\t</Item>
\t<Item class="Lighting" referent="RBX6">
\t\t<Properties><string name="Name">Lighting</string></Properties>
{lighting}\t</Item>
\t<Item class="ServerStorage" referent="RBX7">
\t\t<Properties><string name="Name">ServerStorage</string></Properties>
{server_storage}\t</Item>
</roblox>
"""

GLYPH_MODULE = """\t\t<Item class="ModuleScript" referent="RBX{ref}">
\t\t\t<Properties>
\t\t\t\t<string name="Name">GlyphData{n}</string>
\t\t\t\t<ProtectedString name="Source"><![CDATA[{source}]]></ProtectedString>
\t\t\t</Properties>
\t\t</Item>
"""


def main():
    server = (HERE / "1_ServerScriptService_Moji.lua").read_text(encoding="utf-8")
    client = (HERE / "2_StarterPlayerScripts_Moji.lua").read_text(encoding="utf-8")
    glyph_sources = [
        (HERE / f"glyph_data_{n}.lua").read_text(encoding="utf-8")
        for n in range(1, 5)
    ]
    for name, src in [("server", server), ("client", client)] + [
        (f"glyph{n}", s) for n, s in enumerate(glyph_sources, 1)
    ]:
        assert "]]>" not in src, name
        size = len(src.encode("utf-8"))
        assert size < SCRIPT_LIMIT, f"{name} source {size} bytes >= limit"
        print(f"{name}: {size} bytes")
    assert "文字を盗め" in server and "文字を盗め" in client
    # Luauのメイン関数ローカル変数上限（200個）を超えるとスクリプトが
    # コンパイルできず丸ごと動かない。トップレベルのlocal数を数えて防ぐ。
    import re
    local_vars = 0
    for line in server.splitlines():
        m = re.match(
            r"^local\s+(?:function\s+)?"
            r"([A-Za-z_][\w]*(?:\s*,\s*[A-Za-z_][\w]*)*)", line)
        if m:
            local_vars += len(m.group(1).split(","))
    print(f"server top-level locals: {local_vars}")
    # 宣言数と実際のレジスタ数は一致しない（使われなくなったlocalは
    # 再利用される）。2027-01-02最新v16は宣言202個でluau-compile通過を
    # 確認済み。画面側は上限に当たったため、辞書・倉庫/消耗品/呼ぶ文字/
    # 全体マップ/ポケット/闘技場HUDのブロックを関数化して回避した。
    # 次にlocalを足すときはluau-compileで再確認すること。
    assert local_vars <= 202, f"too many locals: {local_vars}"
    # 達也がStudioで置いた無料アセット（Shop・小屋・木など）。
    # extract_assets.py が最新 .rbxlx から抽出したXML断片をWorkspaceに入れる。
    # スクリプト類は含まれていない。
    assets = (HERE / "assets_fragment.xml").read_text(encoding="utf-8")
    lighting = (HERE / "lighting_fragment.xml").read_text(encoding="utf-8")
    # v16: アセット素材テンプレートはServerStorage直下にある
    server_storage = (HERE / "server_storage_fragment.xml").read_text(
        encoding="utf-8")
    assert "Script" not in assets.replace("ImportedAssets", "")
    assert "Script" not in server_storage.replace("ImportedAssets", "")
    glyph_modules = "".join(
        GLYPH_MODULE.format(ref=10 + i, n=i + 1, source=s)
        for i, s in enumerate(glyph_sources)
    )
    xml = TEMPLATE.format(
        server=server, client=client, assets=assets, lighting=lighting,
        server_storage=server_storage,
        glyph_modules=glyph_modules,
    )
    root = ET.fromstring(xml)
    refs = [i.get("referent") for i in root.iter("Item")]
    assert len(refs) == len(set(refs)), "referent重複"
    scripts = [i for i in root.iter("Item")
               if i.get("class") in ("Script", "LocalScript", "ModuleScript")]
    assert len(scripts) == 6, len(scripts)
    by_name = {}
    for item in scripts:
        name = next(s.text for s in item.iter("string")
                    if s.get("name") == "Name")
        by_name[name] = next(p.text or "" for p in item.iter("ProtectedString"))
    assert by_name["MojiServer"] == server
    assert by_name["MojiClient"] == client
    for n in range(1, 5):
        assert by_name[f"GlyphData{n}"] == glyph_sources[n - 1]
    assert 'makePart("Ground"' in by_name["MojiServer"]
    imported = [i for i in root.iter("Item")
                if i.get("class") in ("Part", "MeshPart", "Model")]
    assert len(imported) > 1000, len(imported)
    print(f"imported asset items: {len(imported)}")
    OUT.write_text(xml, encoding="utf-8")
    print(f"{OUT} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
