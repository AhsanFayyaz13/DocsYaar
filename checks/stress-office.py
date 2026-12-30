"""Run from the workspace root after prepare-office.cjs and create_reading_files.py."""
import hashlib
import io
import json
from pathlib import Path
import random
import subprocess
import sys
import zipfile

sys.path.insert(0, '.tools/fixtures')
from docx import Document
from docx.shared import Inches, RGBColor, Pt
from PIL import Image


def rich_sample():
    doc = Document()
    for i in range(32):
        if i:
            doc.add_page_break()
        title = doc.add_heading(f'Colour and images / {i+1:02d}', 0)
        title.runs[0].font.color.rgb = RGBColor.from_string('04786B')
        run = doc.add_paragraph().add_run('اردو  •  📚  😀  👍🏽  🇵🇰  👩‍💻  ❤️')
        run.font.size = Pt(20)
        # Different JPEG payloads prevent deduplication across pages.
        img = Image.frombytes('RGB', (900, 360), random.Random(i).randbytes(972000))
        buf = io.BytesIO()
        img.save(buf, format='JPEG', quality=65)
        doc.add_picture(buf, width=Inches(5.8))
        table = doc.add_table(rows=12, cols=3)
        table.style = 'Light Shading Accent 2'
        for a, row in enumerate(table.rows):
            for c, cell in enumerate(row.cells):
                cell.text = ['Region','Batch','Amount'][c] if not a else str(i*100+a*3+c)
    doc.save('results/rich.docx')


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


if __name__ == '__main__':
    folder = Path('results/step2')
    folder.mkdir(exist_ok=True, parents=True)
    inputs = {}
    for file in sorted(Path('For testing').iterdir()):
        ext = file.suffix.lower()
        if ext not in {'.docx','.pptx','.xlsx','.pdf'} or file.name.startswith('~$'):
            continue
        if file.stat().st_size > 24*1024**2:
            raise ValueError('Input exceeds Android file limit')
        inputs[file] = digest(file)
        if ext == '.pdf':
            continue  # PDF uses the separate Flutter reader.
        with zipfile.ZipFile(file) as z:
            if (len(z.infolist()) > 2048 or sum(x.file_size for x in z.infolist()) > 32*1024**2
                    or any(x.file_size > 12*1024**2 or 'vbaproject' in x.filename.lower() for x in z.infolist())):
                raise ValueError('Unsupported Office archive')
        target = folder / f'input-{len(inputs)}{ext}'
        target.write_bytes(file.read_bytes())
        if digest(target) != inputs[file]:
            raise ValueError('Input changed during copy')
    names = [f'input-{i}{f.suffix.lower()}' for i,f in enumerate(inputs,1) if f.suffix.lower() != '.pdf']
    if not names:
        raise ValueError('No local Office inputs')
    (folder/'files.json').write_text(json.dumps(names))
    (folder/'sources.json').write_text(json.dumps({f.name:h for f,h in inputs.items()}))
    rich_sample()
    try:
        subprocess.run(['node','checks/office-smoke.cjs','--stress'],check=True)
    finally:
        for file, expected in inputs.items():
            if digest(file) != expected:
                raise ValueError('Source changed during stress run')
        print('Verified original hashes:',len(inputs))
