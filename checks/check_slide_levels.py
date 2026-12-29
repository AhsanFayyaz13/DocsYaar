"""Check just the known bundled fixture and its locally generated copy."""
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent


def outline(path):
    with ZipFile(path) as archive:
        slide = ET.fromstring(archive.read("ppt/slides/slide2.xml"))
    for body in slide.findall(".//{*}txBody"):
        if "LightGBM" in "".join(body.itertext()):
            items = []
            for paragraph in body.findall("{*}p"):
                props = paragraph.find("{*}pPr")
                level = int(props.get("lvl", "0")) if props is not None else 0
                text = "".join(t.text or "" for t in paragraph.findall(".//{*}t"))
                items.append((level, text))
            return items
    raise ValueError(f"Missing list on slide 2 of {path}")


if __name__ == "__main__":
    before = outline(ROOT / "docs_yaar/assets/sample.pptx")
    after = outline(ROOT / "docs_yaar/build/fidelity/edited.pptx")
    print("Original:", before)
    print("Saved:   ", after)
    if before != after:
        raise SystemExit("FAIL: slide 2 paragraph structure or bullet levels changed")
    print("PASS: slide 2 outline preserved")
