#!/usr/bin/env python3
"""patch_footers.py — WPS-compatible page-number field patch for the Launch Kit docx.

Per docx skill references/toc.md:
  1. Front-matter footer (section 2) instrText: PAGE -> PAGE \\* ROMAN \\* MERGEFORMAT
  2. Body footer (section 3) instrText:        PAGE -> PAGE \\* arabic \\* MERGEFORMAT
  3. Remove empty <w:pgNumType/> emitted for the cover section (confuses WPS).

Approach: find sectPr blocks in document.xml in order (cover, front, body); map each
footerReference r:id through word/_rels/document.xml.rels to its footerN.xml; patch
the right footer files; rezip preserving every other entry byte-for-byte.
"""
import re
import shutil
import sys
import zipfile

DOCX = sys.argv[1] if len(sys.argv) > 1 else "/home/z/my-project/download/FLAREX-Uptodown-Launch-Kit.docx"

with zipfile.ZipFile(DOCX, "r") as z:
    names = z.namelist()
    data = {n: z.read(n) for n in names}

doc = data["word/document.xml"].decode("utf-8")
rels = data["word/_rels/document.xml.rels"].decode("utf-8")

# rId -> target (footerN.xml)
rel_map = dict(re.findall(r'<Relationship[^>]*Id="([^"]+)"[^>]*Target="([^"]+)"', rels))
# also handle attribute order variants
for m in re.finditer(r'<Relationship\b[^>]*>', rels):
    tag = m.group(0)
    rid = re.search(r'Id="([^"]+)"', tag)
    tgt = re.search(r'Target="([^"]+)"', tag)
    if rid and tgt:
        rel_map[rid.group(1)] = tgt.group(1)

sect_blocks = re.findall(r"<w:sectPr\b[\s\S]*?</w:sectPr>", doc)
if len(sect_blocks) < 3:
    print(f"WARN: expected 3 sectPr blocks, found {len(sect_blocks)}")

def footer_target(block):
    m = re.search(r'<w:footerReference[^>]*w:type="default"[^>]*r:id="([^"]+)"', block)
    if not m:
        m = re.search(r'<w:footerReference[^>]*r:id="([^"]+)"', block)
    return rel_map.get(m.group(1)) if m else None

targets = [footer_target(b) for b in sect_blocks]
print("section footer targets:", targets)

def patch_footer(fname, fmt):
    key = "word/" + fname.split("/")[-1] if not fname.startswith("word/") else fname
    if key not in data:
        print(f"  SKIP {key}: not in archive")
        return
    xml = data[key].decode("utf-8")
    new_xml, n = re.subn(
        r"(<w:instrText[^>]*>)\s*PAGE\s*(</w:instrText>)",
        rf"\g<1> PAGE \\* {fmt} \\* MERGEFORMAT \g<2>",
        xml,
    )
    data[key] = new_xml.encode("utf-8")
    print(f"  patched {key}: {n} PAGE field(s) -> \\* {fmt}")

# section order in document.xml: 0=cover (no footer), 1=front matter (ROMAN), 2=body (arabic)
if len(targets) >= 3:
    if targets[1]:
        patch_footer(targets[1], "ROMAN")
    if targets[2]:
        patch_footer(targets[2], "arabic")

# remove empty pgNumType (cover section artifact)
doc2, removed = re.subn(r"<w:pgNumType/>", "", doc)
data["word/document.xml"] = doc2.encode("utf-8")
print(f"removed {removed} empty <w:pgNumType/>")

tmp = DOCX + ".tmp"
with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
    for n in names:
        z.writestr(n, data[n])
shutil.move(tmp, DOCX)
print("OK", DOCX)
