* ============================================================
* panel_fe_analysis.do — المشروع الخامس
* أثر الإنفاق الحكومي على نمو القطاعات غير النفطية
* تصميم shift-share: gov_growth_t × gov_share_i مع Two-way FE
* البيانات: panel_gov_spending.csv (من build_panel_stata.py)
* ============================================================

clear all
set more off

* ---------- 1) الاستيراد والإعداد ----------
import delimited "panel_gov_spending.csv", clear varnames(1)

* عينة التقدير فقط (2016Q1+)؛ فترة الأوزان 2011-2015 مستبعدة
* لأن الأوزان قُدّرت منها (فصل صارم يمنع التلوث الميكانيكي)
keep if est_sample == 1

encode sector_id, gen(sec)
xtset sec tq
xtdescribe

* ---------- 2) وصف أولي ----------
summarize growth gov_growth gov_share gov_x_share
xtsum growth gov_x_share

* ---------- 3) النموذج الرئيسي: Two-way FE ----------
* time FE (i.tq) تمتص كل الصدمات المشتركة (نفط، جائحة، سياسة نقدية)
* الأخطاء المعيارية مجمعة على مستوى القطاع
xtreg growth gov_x_share i.tq, fe vce(cluster sec)
estimates store twfe

* التفسير: المعامل = أثر نمو الإنفاق الحكومي على نمو القطاع
* الأكثر حساسية نسبةً إلى الأقل حساسية (أثر تفاضلي، ليس أثراً كلياً)

* ---------- 4) مقارنات وحساسية ----------
* (أ) One-way FE بدون time FE: الأثر المباشر للإنفاق قابل للتقدير هنا
xtreg growth gov_growth gov_x_share, fe vce(cluster sec)
estimates store onefe

* (ب) Random Effects + Hausman (على مواصفة One-way للمقارنة النظيفة)
xtreg growth gov_growth gov_x_share, re
estimates store re1
hausman onefe re1, sigmamore

* (ج) استبعاد فصول الجائحة (2020Q1-2021Q4: tq بين 8080 و8087)
xtreg growth gov_x_share i.tq if !inrange(tq, 8080, 8087), fe vce(cluster sec)
estimates store nocovid

* ---------- 5) جدول النتائج ----------
estimates table twfe onefe nocovid, ///
    keep(gov_x_share gov_growth) b(%9.4f) se(%9.4f) stats(N r2_w)

* ---------- 6) تصدير ----------
* ssc install estout, replace   // مرة واحدة إذا غير مثبت
* esttab twfe onefe nocovid using results.rtf, se r2 replace ///
*     keep(gov_x_share gov_growth) title("Government Spending and Sectoral Growth")

* ملاحظات منهجية للتقرير:
* 1. الأوزان مقدَّرة من فترة أولية منفصلة (generated regressors) —
*    الأخطاء المعيارية لا تعكس عدم يقين تقدير الأوزان (قيد يُذكر صراحة).
* 2. أثر النفط المشترك ممتص بالكامل في time FE؛ تفاعل نفطي تفاضلي
*    يتطلب سلسلة سعر فصلية (robustness مؤجل).
* 3. serial correlation داخل القطاعات: vce(cluster) يعالجها؛
*    xtserial متاح كاختبار رسمي إذا طُلب.
