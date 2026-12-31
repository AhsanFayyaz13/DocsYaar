"""Generate an offline workbook for tool/sheet_preview_test.dart."""
from pathlib import Path
from xlsxwriter import Workbook

out = Path(__file__).resolve().parents[1] / 'results' / 'sheet-preview.xlsx'
out.parent.mkdir(exist_ok=True)
with Workbook(out, {'in_memory': True}) as book:
    sheet = book.add_worksheet('Results')
    sheet.set_column('A:C', 15)
    sheet.write_row(0, 0, ['Region', 'Score', 'Status'])
    for i, row in enumerate([('North', 85, 'Pass'), ('South', 31, 'Review'),
                             ('East', 60, 'Pass'), ('West', -10, 'Review')], 1):
        sheet.write_row(i, 0, row)
    red = book.add_format({'bg_color': '#FECACA', 'font_color': '#991B1B', 'bold': True})
    green = book.add_format({'bg_color': '#BBF7D0'})
    yellow = book.add_format({'bg_color': '#FDE68A'})
    sheet.conditional_format('B2:B5', {'type': 'cell', 'criteria': '<', 'value': 50,
                                       'format': red, 'stop_if_true': True})
    sheet.conditional_format('B2:B5', {'type': 'cell', 'criteria': '>=', 'value': 80, 'format': green})
    sheet.conditional_format('B2:B5', {'type': 'cell', 'criteria': 'between',
                                       'minimum': 0, 'maximum': 79, 'format': yellow})
    sheet.conditional_format('C2:C5', {'type': 'text', 'criteria': 'containing', 'value': 'Review', 'format': red})
    sheet.write_formula('B6', '=SUM(B2:B5)', None, 166)
    sheet.conditional_format('B6', {'type': 'cell', 'criteria': '==', 'value': 166, 'format': green})
    chart = book.add_chart({'type': 'column'})
    chart.add_series({'name': 'Scores', 'categories': '=Results!$A$2:$A$5',
                      'values': '=Results!$B$2:$B$5'})
    chart.set_title({'name': 'Regional scores'})
    sheet.insert_chart('E2', chart)
    other = book.add_worksheet('Notes')
    other.write('B3', 31)
print(out)
