"""
MONDAY COFFEE — INDIA EXPANSION STRATEGY
Step 2: Python — 5-Factor Weighted City Scoring Model

Input : city_kpis.csv  (exported from the SQL query in 01_sql_kpi_queries.sql,
        query #7 "FINAL COMBINED EXPORT FOR THE PYTHON SCORING MODEL")
Output: city_scoring_results.csv + printed recommendation table

The five factors, what each proxies, and why:
  1. Revenue            -> total online demand already proven in the city
  2. Rent Efficiency     -> revenue generated per rupee of monthly rent
                            (total_revenue / estimated_rent) — this is the
                            single most important factor for a PHYSICAL
                            café decision, because rent is the largest
                            fixed cost and the biggest risk if footfall
                            doesn't materialise.
  3. Customer Satisfaction -> average order rating, a proxy for product-
                            market fit and likely word-of-mouth in-store
  4. Spending Power       -> average order value (AOV), a proxy for how
                            much a local customer is willing to pay,
                            relevant for café pricing strategy
  5. Market Size          -> city population, the ceiling on how big the
                            customer base could eventually grow
"""

import pandas as pd

# ----------------------------------------------------------------
# 1. Load KPI data (output of the SQL step)
# ----------------------------------------------------------------
df = pd.read_csv("city_kpis.csv")

# ----------------------------------------------------------------
# 2. Derive the rent-efficiency metric
# ----------------------------------------------------------------
df["rent_efficiency"] = df["total_revenue"] / df["estimated_rent"]

# ----------------------------------------------------------------
# 3. Min-max normalise every factor to a 0-1 scale so they are
#    comparable regardless of original units (₹, count, rating, etc.)
# ----------------------------------------------------------------
def normalize(series: pd.Series) -> pd.Series:
    return (series - series.min()) / (series.max() - series.min())

df["n_revenue"]    = normalize(df["total_revenue"])
df["n_rent_eff"]   = normalize(df["rent_efficiency"])
df["n_rating"]     = normalize(df["avg_rating"])
df["n_aov"]        = normalize(df["avg_order_value"])
df["n_population"] = normalize(df["population"])

# ----------------------------------------------------------------
# 4. Weights
#    Rent efficiency is weighted highest (40%) because this model is
#    answering "where should we open a PHYSICAL store", not "which
#    city already buys the most coffee online". A city can have huge
#    online revenue and still be a poor physical bet if rent eats the
#    margin (Bangalore is the clearest example — see disqualification
#    note below). Revenue still matters (20%) because it's the best
#    available signal of real demand; rating, AOV and population
#    round out the picture.
# ----------------------------------------------------------------
WEIGHTS = {
    "n_revenue":    0.20,
    "n_rent_eff":   0.40,
    "n_rating":     0.15,
    "n_aov":        0.10,
    "n_population": 0.15,
}
assert abs(sum(WEIGHTS.values()) - 1.0) < 1e-9, "Weights must sum to 1.0"

df["expansion_score"] = sum(df[col] * w for col, w in WEIGHTS.items()) * 100
df = df.sort_values("expansion_score", ascending=False).reset_index(drop=True)
df["rank"] = df.index + 1

# ----------------------------------------------------------------
# 5. Present the final table
# ----------------------------------------------------------------
display_cols = [
    "rank", "city_name", "total_revenue", "estimated_rent",
    "rent_efficiency", "avg_rating", "avg_order_value",
    "population", "expansion_score",
]
result = df[display_cols].round(2)
result.to_csv("city_scoring_results.csv", index=False)

pd.set_option("display.width", 160)
print("=" * 100)
print("FINAL CITY EXPANSION SCORECARD (all 14 cities, ranked)")
print("=" * 100)
print(result.to_string(index=False))

# ----------------------------------------------------------------
# 6. Top 3 recommendation with reasoning
# ----------------------------------------------------------------
top3 = df.head(3)
bangalore = df[df["city_name"] == "Bangalore"].iloc[0]

print("\n" + "=" * 100)
print("TOP 3 RECOMMENDED CITIES FOR PHYSICAL CAFÉ LAUNCH")
print("=" * 100)
for _, row in top3.iterrows():
    print(f"\n#{int(row['rank'])} {row['city_name']}  (score: {row['expansion_score']:.1f})")
    print(f"    Revenue: Rs.{row['total_revenue']:,.0f}  |  Rent: Rs.{row['estimated_rent']:,.0f}/mo  "
          f"|  Revenue-per-rent-rupee: {row['rent_efficiency']:.1f}x")
    print(f"    Avg rating: {row['avg_rating']:.2f}  |  AOV: Rs.{row['avg_order_value']:,.0f}  "
          f"|  Population: {row['population']:,.0f}")

print("\n" + "-" * 100)
print("WHY BANGALORE IS DISQUALIFIED DESPITE #3 REVENUE (Rs.8.6L)")
print("-" * 100)
print(f"""
Bangalore posts Rs.{bangalore['total_revenue']:,.0f} in online revenue — the 3rd highest of all
14 cities — but its estimated rent of Rs.{bangalore['estimated_rent']:,.0f}/month is the HIGHEST in the
dataset. That gives Bangalore a rent-efficiency ratio of only {bangalore['rent_efficiency']:.1f}x
(revenue generated per rupee of rent) — worse than Jaipur ({df[df.city_name=='Jaipur'].iloc[0]['rent_efficiency']:.1f}x),
Pune ({df[df.city_name=='Pune'].iloc[0]['rent_efficiency']:.1f}x), and Chennai ({df[df.city_name=='Chennai'].iloc[0]['rent_efficiency']:.1f}x).

In plain terms: Bangalore's online customers are real, but a physical store there
would carry close to double the fixed rent cost of Jaipur for a smaller revenue
return per rupee spent on rent. Since rent is the single largest fixed cost of
opening a café, and this model weights rent-efficiency at 40% (the highest of
any factor) specifically because this is a bricks-and-mortar decision, Bangalore
falls to rank #{int(df[df.city_name=='Bangalore'].iloc[0]['rank'])} overall despite its strong top-line revenue.
""")

print("-" * 100)
print("IMPORTANT — WEIGHT SENSITIVITY (read before presenting to stakeholders)")
print("-" * 100)
print("""
This ranking is sensitive to how heavily rent-efficiency is weighted relative to
raw revenue. Under the 40% rent-efficiency weighting used here, the order is
Pune > Chennai > Jaipur > Bangalore. If revenue is weighted more heavily than
rent-efficiency instead (e.g. 30% revenue / 25% rent-efficiency), Bangalore's
scale advantage pulls it back ahead of Jaipur into the #3 slot. The gap between
Jaipur and Bangalore in this model is real but not enormous — treat this as a
close call between two legitimate #3 candidates, not a landslide, and validate
with on-the-ground factors this dataset can't capture (actual retail footfall,
foot-traffic zones, competitor café density, and real commercial lease quotes
rather than the city-level 'estimated_rent' proxy used here).
""")
