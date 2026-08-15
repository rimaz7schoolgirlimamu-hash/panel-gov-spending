# -*- coding: utf-8 -*-
"""
build_panel_stata.py — المشروع الخامس (Panel FE في Stata)
أثر الإنفاق الحكومي على نمو القطاعات غير النفطية — تصميم shift-share

يبني من DataSaudi:
  1) نمو الناتج الفصلي (YoY) لعشرة قطاعات غير نفطية، 2010Q1–2026Q1
  2) نمو الاستهلاك الحكومي النهائي (G) من الحسابات القومية
  3) أوزان الحساسية القطاعية من الفترة الأولية (2011–2015):
     لكل قطاع i: انحدار growth_i على gov_growth → المعامل = الوزن w_i
  4) التفاعل: gov_growth_t × w_i  (متغير المعالجة في Two-way FE)

عينة التقدير الرئيسية: 2016Q1–2026Q1 (منفصلة تماماً عن فترة الأوزان)

المخرجات:
  panel_gov_spending.csv — جاهز للاستيراد في Stata
  sector_weights.csv     — الأوزان المقدَّرة وتشخيصها
  panel_fe_analysis.do   — ملف Stata كامل (استيراد، xtset، تقدير، اختبارات)
"""

import json
import time
import urllib.request
import urllib.parse
import numpy as np
import pandas as pd

BASE = "https://api.datasaudi.sa/tesseract/data.jsonrecords?"
GDP_CUBE = "gastat_seasonally_adjusted_real_gdp_by_economic_activity"
EXP_CUBE = "gastat_gdp_by_expenditure_components_quarterly"
MEASURE = "Seasonally Adjusted Real GDP"
OIL_SECTOR = "B"                      # يُستبعد (نفطي)
PRE_END = "2015Q4"                    # نهاية فترة الأوزان
EST_START = "2016Q1"                  # بداية عينة التقدير


def fetch(params: dict, tries: int = 4) -> pd.DataFrame:
    url = BASE + urllib.parse.urlencode(params)
    for i in range(tries):
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                payload = json.load(r)
            return pd.DataFrame(payload["data"])
        except Exception:
            if i == tries - 1:
                raise
            time.sleep(6)


def qperiod(s: pd.Series) -> pd.PeriodIndex:
    return pd.PeriodIndex(s.str.replace("-", ""), freq="Q")


# ---------- 1) الناتج القطاعي ----------
gdp = fetch({"cube": GDP_CUBE,
             "drilldowns": "Quarter,Economic Sectors",
             "measures": MEASURE})
gdp = gdp[gdp["Economic Sectors ID"] != OIL_SECTOR].copy()
gdp["quarter"] = qperiod(gdp["Quarter"])
gdp = gdp.rename(columns={"Economic Sectors ID": "sector_id",
                          "Economic Sectors": "sector",
                          MEASURE: "gdp"})
gdp = gdp.sort_values(["sector_id", "quarter"])
gdp["growth"] = gdp.groupby("sector_id")["gdp"].pct_change(4) * 100

# ---------- 2) الاستهلاك الحكومي ----------
exp = fetch({"cube": EXP_CUBE,
             "drilldowns": "Quarter,Sub Component",
             "measures": MEASURE})
gov = exp[exp["Sub Component"] == "Govt. Final Consumption Expenditure"].copy()
gov["quarter"] = qperiod(gov["Quarter"])
gov = gov.sort_values("quarter")
gov["gov_growth"] = gov[MEASURE].pct_change(4) * 100
gov = gov[["quarter", "gov_growth"]]

# ---------- 3) الأوزان من الفترة الأولية ----------
panel = gdp[["sector_id", "sector", "quarter", "growth"]].merge(
    gov, on="quarter", how="inner").dropna()

pre = panel[panel["quarter"] <= PRE_END]
weights = []
for sid, g in pre.groupby("sector_id"):
    x, y = g["gov_growth"].values, g["growth"].values
    beta = np.cov(x, y, ddof=1)[0, 1] / np.var(x, ddof=1)   # ميل OLS بسيط
    corr = np.corrcoef(x, y)[0, 1]
    weights.append({"sector_id": sid,
                    "sector": g["sector"].iloc[0],
                    "gov_share": round(beta, 4),
                    "pre_corr": round(corr, 3),
                    "pre_n": len(g)})
w = pd.DataFrame(weights)

# ---------- 4) التفاعل وعينة التقدير ----------
panel = panel.merge(w[["sector_id", "gov_share"]], on="sector_id")
panel["gov_x_share"] = panel["gov_growth"] * panel["gov_share"]
panel["est_sample"] = (panel["quarter"] >= EST_START).astype(int)

# ترميز رقمي للقطاع + متغير زمني رقمي (لـ xtset في Stata)
panel["sector_num"] = panel["sector_id"].astype("category").cat.codes + 1
panel["tq"] = panel["quarter"].dt.year * 4 + panel["quarter"].dt.quarter - 1
panel["quarter"] = panel["quarter"].astype(str)

out_cols = ["sector_num", "sector_id", "sector", "quarter", "tq",
            "growth", "gov_growth", "gov_share", "gov_x_share", "est_sample"]
panel[out_cols].to_csv("panel_gov_spending.csv", index=False)
w.to_csv("sector_weights.csv", index=False)

est = panel[panel["est_sample"] == 1]
print(f"الأوزان (فترة أولية حتى {PRE_END}):")
print(w.sort_values("gov_share", ascending=False).to_string(index=False))
print(f"\nعينة التقدير: {est['sector_id'].nunique()} قطاعات × "
      f"{est['quarter'].nunique()} فصلاً = {len(est)} مشاهدة "
      f"({est['quarter'].min()} → {est['quarter'].max()})")
print("تم الحفظ: panel_gov_spending.csv, sector_weights.csv")
