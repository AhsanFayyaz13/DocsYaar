"""Generate synthetic Office documents for DocsYaar reading tests."""
from pathlib import Path
from random import Random
from docx import Document
from pptx import Presentation
from xlsxwriter import Workbook

out = Path(__file__).resolve().parents[1] / 'results' / 'DocsYaar-Reading'
out.mkdir(parents=True, exist_ok=True)
rng = Random(42)
cities = ['Karachi', 'Lahore', 'Multan', 'Peshawar', 'Quetta', 'Islamabad']
doc = Document()
slides = Presentation()
for n in range(1, 31):
    city = cities[(n - 1) % len(cities)]
    if n > 1:
        doc.add_page_break()
    doc.add_heading(f'{n:02} / 30    {city} field report', 1)
    slide = slides.slides.add_slide(slides.slide_layouts[1])
    slide.shapes.title.text = f'{n:02} / 30    {city} operations'
    points = []
    for k in range(1, 7):
        count = rng.randint(300, 800)
        pending = rng.randint(1, 80)
        points.append(f'Depot {k}    {count} shipments, {pending} pending')
        para = doc.add_paragraph()
        para.add_run(f'Depot {k}    ').bold = True
        para.add_run(f'Of {count} scheduled shipments, {pending} await dispatch. '
                     f'The remaining {count-pending} left for {rng.choice(cities)}. '
                     f'Check manifest DY-{n:02}-{k} before allocating the next truck.')
    slide.placeholders[1].text = '\n'.join(points)
    table = doc.add_table(rows=2, cols=3)
    table.style = 'Table Grid'
    for row, values in zip(table.rows, [['Region','Depots','Report'], [city,'6',str(n)]]):
        for cell, value in zip(row.cells, values):
            cell.text = value
    doc.add_paragraph(f'End of report {n} / 30')
doc.save(out / 'Field-reports.docx')
slides.save(out / 'Depot-review.pptx')
with Workbook(out / 'Shipment-ledger.xlsx', {'in_memory':True}) as book:
    header = book.add_format({'bold':True,'bg_color':'#D9F1FF'})
    for name in ['Dispatch', 'Returns', 'Inventory']:
        sheet = book.add_worksheet(name)
        sheet.set_column('A:O', 14)
        sheet.freeze_panes(1, 2)
        sheet.write_row(0, 0, ['Reference','City'] + [f'Month {i}' for i in range(1,13)] + ['Total'], header)
        for i in range(1, 1001):
            values = [rng.randint(1,5000) for _ in range(12)]
            sheet.write_row(i, 0, [f'{name[:3]}-{i:04}',rng.choice(cities)] + values)
            sheet.write_formula(i, 14, f'=SUM(C{i+1}:N{i+1})', None, sum(values))
