# ============================================================
# panel_fe_analysis.R — المشروع الخامس
# أثر الإنفاق الحكومي على نمو القطاعات غير النفطية
# تصميم shift-share: gov_growth_t × gov_share_i مع Two-way FE
# البديل الكامل لملف Stata (panel_fe_analysis.do) بمكتبة fixest
#
# التثبيت مرة واحدة:  install.packages(c("fixest", "plm"))
# التشغيل:            source("panel_fe_analysis.R")
# ============================================================

library(fixest)
library(plm)      # لاختبار Hausman فقط

# ---------- 1) الاستيراد والإعداد ----------
panel <- read.csv("panel_gov_spending.csv")

# عينة التقدير فقط (2016Q1+)؛ فترة الأوزان 2011-2015 مستبعدة
# لأن الأوزان قُدّرت منها (فصل صارم يمنع التلوث الميكانيكي)
est <- subset(panel, est_sample == 1)

cat("أبعاد العينة:", length(unique(est$sector_id)), "قطاعات ×",
    length(unique(est$quarter)), "فصلاً =", nrow(est), "مشاهدة\n\n")

# ---------- 2) وصف أولي ----------
print(summary(est[, c("growth", "gov_growth", "gov_share", "gov_x_share")]))

# ---------- 3) النموذج الرئيسي: Two-way FE ----------
# آثار ثابتة للقطاع والفصل معاً؛ time FE تمتص كل الصدمات
# المشتركة (نفط، جائحة، سياسة نقدية). أخطاء مجمعة قطاعياً.
m_twfe <- feols(growth ~ gov_x_share | sector_id + tq,
                data = est, cluster = ~sector_id)

# ---------- 4) مقارنات وحساسية ----------
# (أ) One-way FE: الأثر المباشر للإنفاق قابل للتقدير بغياب time FE
m_onefe <- feols(growth ~ gov_growth + gov_x_share | sector_id,
                 data = est, cluster = ~sector_id)

# (ب) استبعاد فصول الجائحة (2020-2021)
covid_q <- as.vector(outer(2020:2021, 1:4,
                           function(y, q) paste0(y, "Q", q)))
m_nocovid <- feols(growth ~ gov_x_share | sector_id + tq,
                   data = subset(est, !(quarter %in% covid_q)),
                   cluster = ~sector_id)

# (ج) Hausman: FE مقابل RE (على مواصفة One-way للمقارنة النظيفة)
pd     <- pdata.frame(est, index = c("sector_id", "tq"))
h_fe   <- plm(growth ~ gov_growth + gov_x_share, data = pd, model = "within")
h_re   <- plm(growth ~ gov_growth + gov_x_share, data = pd, model = "random")
print(phtest(h_fe, h_re))

# ---------- 5) جدول النتائج ----------
print(etable(m_twfe, m_onefe, m_nocovid,
       headers = c("TWFE", "One-way FE", "TWFE no-COVID"),
       se.below = TRUE, fitstat = ~ n + r2 + wr2))

# تصدير الجدول (اختياري):
# print(etable(m_twfe, m_onefe, m_nocovid, file = "results_table.tex", replace = TRUE)


# ---------- 6) Robustness: تعريف بديل للتعرض ----------
# الوزن البديل = متوسط حصة القطاع من الناتج غير النفطي (2011-2015)
# يقيس "الحجم/الأهمية" بدل "الحساسية المقدَّرة" — تعريفان مختلفان
# للتعرض، والارتباط الرتبي بينهما 0.39 فقط (ليسا نفس الشيء).
m_alt     <- feols(growth ~ gov_x_share_alt | sector_id + tq,
                   data = est, cluster = ~sector_id)
m_both    <- feols(growth ~ gov_x_share + gov_x_share_alt | sector_id + tq,
                   data = est, cluster = ~sector_id)
m_alt_nc  <- feols(growth ~ gov_x_share_alt | sector_id + tq,
                   data = subset(est, !(quarter %in% covid_q)), cluster = ~sector_id)

print(etable(m_twfe, m_alt, m_both, m_alt_nc,
       headers = c("وزن حساسية", "وزن حصة", "الوزنان", "وزن حصة بلا كورونا"),
       se.below = TRUE, fitstat = ~ n + wr2))

# ملاحظات منهجية للتقرير:
# 1. الأوزان مقدَّرة من فترة أولية منفصلة (generated regressors) —
#    الأخطاء المعيارية لا تعكس عدم يقين تقدير الأوزان (قيد يُذكر صراحة).
# 2. أثر النفط المشترك ممتص بالكامل في time FE؛ تفاعل نفطي تفاضلي
#    يتطلب سلسلة سعر فصلية (robustness مؤجل).
# 3. الارتباط التسلسلي داخل القطاعات: cluster(sector) يعالجه.
