"""Verify the private DOCX output of tool/word_picture_test.dart with python-docx."""
from pathlib import Path
from zipfile import ZipFile
import xml.etree.ElementTree as ET

from docx import Document

ROOT = Path("results/step2")
DRAWING = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}drawing"


def load(name):
    path = ROOT / name
    doc = Document(path)
    with ZipFile(path) as package:
        assert package.testzip() is None
        root = ET.fromstring(package.read("word/document.xml"))
        drawings = [
            [(node.tag, node.attrib, node.text) for node in drawing.iter()]
            for drawing in root.iter(DRAWING)
        ]
        media = {n: package.read(n) for n in package.namelist() if n.startswith("word/media/")}
    return doc, drawings, media


if __name__ == "__main__":
    source, before, originals = load("picture.docx")
    saved, after, copies = load("edited-picture.docx")
    assert before == after and len(before) == 10, "Drawing attributes or layout changed"
    assert originals == copies, "Media changed"
    assert [p.text for p in source.paragraphs] == [p.text for p in saved.paragraphs[:-1]], "Text changed"
    assert saved.paragraphs[-1].text == "DocsYaar verification"
    assert saved.paragraphs[-1].runs[0].bold, "Bold formatting lost"
    print(f"Verified {len(source.paragraphs)} paragraphs, {len(after)} drawings, "
          f"{len(copies)} media parts and bold edit.")
