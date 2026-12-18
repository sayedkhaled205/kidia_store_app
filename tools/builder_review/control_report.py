"""Create a local, Arabic, searchable index of the synthetic builder checks."""
from html import escape
import json
from pathlib import Path
import sys

base = Path(sys.argv[1])
pages = {}
for file in sys.argv[2:]:
    data = json.loads((base / file).read_text(encoding='utf-8-sig'))
    if data['failures'] or data['localFixes']:
        raise ValueError('Use only successful unmodified candidate runs.')
    pages.update(data['screens'])
labels = {
    'app-icon':'أيقونة التطبيق', 'splash':'شاشة البداية', 'home-builder':'الرئيسية',
    'home-blocks':'عناصر الرئيسية', 'category-builder':'الأقسام', 'catalog-builder':'الكتالوج',
    'product-builder':'المنتج', 'wishlist-builder':'المفضلة', 'account-builder':'الحساب',
    'checkout-builder':'إتمام الطلب',
}
kinds = {'controls':'حقل', 'widgets':'عنصر مركّب', 'loaded':'إعادة فتح المحرر'}
rows = []
choices = []
def status(value):
    if value is None:
        return '<span aria-label="خارج نطاق الاختبار">—</span>'
    return '<b>نجح</b>' if value else 'فشل'

for key, label in labels.items():
    page = pages[key]
    choices.append(f'<option value="{key}">{label} ({len(page["controls"])})</option>')
    for kind, display in kinds.items():
        for field in page.get(kind, []):
            text = field.get('section', '') + ' ' + field['name']
            if 'index' in field:
                text += ' #' + str(field['index']+1)
            rows.append(f'<tr data-p="{key}" data-k="{kind}"><td>{label}</td><td>{display}</td>'
                        f'<td><code dir="ltr">{escape(text.strip())}</code></td>'
                        + ''.join('<td>'+status(field.get(test))+'</td>' for test in ['save','preview','restore'])
                        + '</tr>')
html = """<!DOCTYPE html><html dir="rtl" lang="ar"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>مراجعة عناصر البيلدر</title>
<style>
*{box-sizing:border-box}body{background:#f2f7f6;color:#173d37;margin:0;font:16px/1.7 Tahoma,Arial,sans-serif}
main{width:min(1130px,94%);margin:3rem auto}h1,h2,p{margin:0 0 10px}h1{font-size:clamp(25px,4vw,34px)}
h2{font-size:20px}header,section{border:1px solid #d4e2de;border-radius:18px;background:white;padding:clamp(16px,3vw,28px);margin-bottom:18px}
header{background:#10483f;color:white}header small{color:#b0e4d1}b{color:#117153}label{font-size:14px;min-width:185px;flex:1}
.filters{display:flex;flex-wrap:wrap;gap:10px;margin:15px 0}
input,select{width:100%;padding:.68rem;background:#f9fbfb;border:1px solid #afc6c0;font:inherit;color:inherit;border-radius:8px}
.scroll{overflow:auto;max-height:68vh}table{border-collapse:separate;border-spacing:0;width:100%;text-align:right;font-size:14px}
td,th{border-bottom:1px solid #e4ece9;padding:10px;white-space:nowrap}th{background:#deeee8;position:sticky;top:0}
code{display:block;direction:ltr;text-align:left;white-space:normal;overflow-wrap:anywhere;min-width:238px}
output{font-weight:bold;color:#216854}tr:hover td{background:#f3faf6}
</style><main><header><small>WooMobile · ١٨ ديسمبر ٢٠٢٦</small><h1>مراجعة عناصر البيلدر</h1>
<p>نتائج فحص النماذج للصفحات التسع، بما فيها الـ١٧ نوعًا من عناصر الصفحة الرئيسية. أرقام القائمة تحسب الحقول فقط. تعرض النتائج أيضًا اختبارات العناصر المركّبة وإعادة فتح محرر المنتج.</p></header>
<section><h2>إزاي تقرأ النتائج</h2>
<p>غيّرنا قيمة في كل مجموعة حقول على متجر تجريبي، وراجعنا البيانات اللي بيجهّزها البيلدر للحفظ وللمعاينة. اختبرنا رجوع القيم في المحرر عند توفر الاختبار. الشرطة تعني إن الخطوة دي خارج نطاق الاختبار.</p>
<p>اختبار أيقونة التطبيق استخدم صورًا افتراضية. بعض الحقول مشروطة باختيار العنصر المناسب. ترتيب هيدر الحساب ثابت، وقيم الترتيب القديمة محفوظة للتوافق. ما نشرناش تصميم متجر وما غيّرناش بيانات العملاء.</p>
<p>اختبارات النماذج ما بتثبتش لوحدها العرض على الموبايل. اتفحصت ١١٢ قيمة مشتركة في كود المعاينة والتطبيق مع اختبارات مستقلة للشاشات. إصلاحات كود الموبايل محتاجة إصدار جديد عشان توصل للأجهزة.</p></section>
<section><h2>نتيجة كل إعداد</h2><div class="filters"><label>الصفحة<select id="page"><option value="">كل الصفحات</option>""" + ''.join(choices) + """</select></label><label>نوع الاختبار<select id="kind"><option value="">الكل</option><option value="controls">الحقول</option><option value="widgets">العناصر المركّبة</option><option value="loaded">إعادة فتح المحرر</option></select></label>
<label>البحث باسم الإعداد أو الصفحة<input id="find" type="search" placeholder="مثلاً cart أو الحساب"></label></div>
<output id="total" aria-live="polite"></output>
<div class="scroll"><table><thead><tr><th>الصفحة</th><th>الاختبار</th><th>اسم الإعداد في البيلدر</th><th>بيانات الحفظ</th><th>بيانات المعاينة</th><th>الاسترجاع</th></tr></thead>
<tbody>""" + ''.join(rows) + """</tbody></table></div></section></main>
<script>
const page=document.querySelector('#page'), kind=document.querySelector('#kind'), query=document.querySelector('#find');
const rows=Array.from(document.querySelectorAll('tbody tr'),row=>[row,row.textContent.toLowerCase()]);
function filter(){
 const q=query.value.toLowerCase().trim();let count=0;
 for(const [row,label] of rows){
   row.hidden=!!((page.value&&row.dataset.p!==page.value)||(kind.value&&row.dataset.k!==kind.value)||!label.includes(q));
   if(!row.hidden)count++;
 }
 document.querySelector('#total').textContent='عدد النتائج المعروضة '+count.toLocaleString('ar-EG');
}
for(const field of [page,kind,query])field.addEventListener('input',filter);
filter();
</script></html>"""
(base.parent / 'builder-audit.html').write_text(html, encoding='utf-8')
print(len(rows),'checks')
