"""
Phase 2 - Exploratory Data Analysis (EDA)
Customer Support Intelligence project

Explores the ticket dataset to surface patterns in resolution rates,
satisfaction scores, and priority assignment.
"""

import pandas as pd
import numpy as np
import matplotlib.pyplot as plt

# ============================================================
# 1. LOAD THE DATA
# ============================================================
df = pd.read_csv("../data/customer_support_tickets.csv")

print("Rows and columns:", df.shape)
print("\nColumn names:")
print(df.columns.tolist())


# ============================================================
# 2. ADD TWO SIMPLE FLAG COLUMNS
#    Binary flags for key outcomes used throughout the analysis.
# ============================================================
# 1 if the ticket is NOT closed (still Open or Pending)
df["unresolved"] = np.where(df["Ticket Status"] != "Closed", 1, 0)

# 1 if the customer gave a low score (1 or 2 out of 5)
df["poor_score"] = np.where(df["Customer Satisfaction Rating"] <= 2, 1, 0)


# ============================================================
# 3. MISSING DATA CHECK
#    Identify which columns have gaps and why.
# ============================================================
print("\n--- Missing values per column ---")
print(df.isnull().sum())

# Satisfaction, Resolution and the time fields are only filled
# for CLOSED tickets - that's expected, not a data error.


# ============================================================
# 4. INSIGHT 1 - How many tickets actually get resolved?
# ============================================================
status_counts = df["Ticket Status"].value_counts()
print("\n--- Ticket status breakdown ---")
print(status_counts)

resolved_pct = round(100 * (df["unresolved"] == 0).mean(), 1)
print(f"\nINSIGHT: Only {resolved_pct}% of tickets are resolved. "
      f"The other {round(100-resolved_pct,1)}% are stuck.")

plt.figure(figsize=(7, 4))
status_counts.plot(kind="bar", color="steelblue")
plt.title("Ticket Status - most tickets are not closed")
plt.ylabel("Number of tickets")
plt.xticks(rotation=0)
plt.tight_layout()
plt.savefig("charts/01_ticket_status.png")
plt.close()


# ============================================================
# 5. INSIGHT 2 - What does customer satisfaction look like?
#    The average score is near 3, but averages hide the shape.
#    Is it a bell curve or a flat spread?
# ============================================================
closed = df[df["Ticket Status"] == "Closed"]
score_counts = closed["Customer Satisfaction Rating"].value_counts().sort_index()
print("\n--- Satisfaction score counts (closed tickets) ---")
print(score_counts)

avg_score = round(closed["Customer Satisfaction Rating"].mean(), 2)
print(f"\nINSIGHT: Average score is {avg_score}, but the scores are almost "
      f"evenly spread from 1 to 5 - so the average hides a lot.")

plt.figure(figsize=(7, 4))
score_counts.plot(kind="bar", color="darkorange")
plt.title("Customer Satisfaction - flat, not bell-shaped")
plt.xlabel("Score (1 = worst, 5 = best)")
plt.ylabel("Number of tickets")
plt.xticks(rotation=0)
plt.tight_layout()
plt.savefig("charts/02_satisfaction.png")
plt.close()


# ============================================================
# 6. INSIGHT 3 - Which product categories get stuck the most?
#    Grouping by category and taking the mean of the unresolved
#    flag gives the unresolved rate per product line.
# ============================================================
# category grouping inferred from product names
def get_category(name):
    name = str(name)
    if name in ["iPhone", "Sony Xperia", "Google Pixel"]:
        return "Smartphones"
    if name in ["MacBook Pro", "Dell XPS", "HP Pavilion",
                "Microsoft Surface", "Lenovo ThinkPad", "Asus ROG"]:
        return "Laptops & Computers"
    if name in ["LG Smart TV", "LG OLED", "Sony 4K HDR TV"]:
        return "TVs & Displays"
    if name in ["Apple AirPods", "Bose QuietComfort", "Bose SoundLink Speaker"]:
        return "Audio"
    if name in ["Canon EOS", "GoPro Hero", "GoPro Action Camera",
                "Nikon D", "Canon DSLR Camera"]:
        return "Cameras & Drones"
    if name in ["Autodesk AutoCAD", "Adobe Photoshop", "Microsoft Office"]:
        return "Software"
    return "Smart Home & Other"

df["category"] = df["Product Purchased"].apply(get_category)

category_rate = (df.groupby("category")["unresolved"].mean() * 100).round(1)
category_rate = category_rate.sort_values()
print("\n--- Unresolved rate by category (%) ---")
print(category_rate)

overall_rate = round(df["unresolved"].mean() * 100, 1)
print(f"\nINSIGHT: '{category_rate.idxmax()}' is worst at {category_rate.max()}%, "
      f"vs the overall {overall_rate}%. But the gap is small - "
      f"no single category is the whole problem.")

plt.figure(figsize=(8, 5))
category_rate.plot(kind="barh", color="steelblue")
plt.axvline(overall_rate, color="red", linestyle="--",
            label=f"overall avg ({overall_rate}%)")
plt.title("Unresolved Rate by Product Category")
plt.xlabel("% of tickets unresolved")
plt.legend()
plt.tight_layout()
plt.savefig("charts/03_category_rate.png")
plt.close()


# ============================================================
# 7. INSIGHT 4 - Does 'priority' actually mean anything?
#    For each ticket type, what % falls
#    into each priority. If it's ~25% everywhere, priority is random.
# ============================================================
priority_table = pd.crosstab(
    df["Ticket Type"], df["Ticket Priority"], normalize="index"
) * 100
priority_table = priority_table[["Low", "Medium", "High", "Critical"]].round(1)
print("\n--- Priority split within each ticket type (%) ---")
print(priority_table)

print("\nINSIGHT: Every ticket type is roughly 25% in each priority level. "
      "That means priority is NOT based on the issue - it looks random. "
      "This is the main reason an AI triage layer would add value.")

plt.figure(figsize=(8, 5))
plt.imshow(priority_table, cmap="Blues", aspect="auto")
plt.colorbar(label="% of ticket type")
plt.xticks(range(4), priority_table.columns)
plt.yticks(range(len(priority_table.index)), priority_table.index)
plt.title("Priority is ~25% across every type (essentially random)")
# write the numbers into each cell
for i in range(priority_table.shape[0]):
    for j in range(priority_table.shape[1]):
        plt.text(j, i, priority_table.iloc[i, j],
                 ha="center", va="center", fontsize=9)
plt.tight_layout()
plt.savefig("charts/04_priority_heatmap.png")
plt.close()


# ============================================================
# 8. INSIGHT 5 - Backlog by ticket type (volume, not rate)
#    Rates can mislead. Let's see the actual NUMBER of stuck
#    tickets in each type - that's what an ops manager staffs for.
# ============================================================
backlog = df.groupby("Ticket Type")["unresolved"].agg(["sum", "count"])
backlog.columns = ["stuck_tickets", "total_tickets"]
backlog["resolved_tickets"] = backlog["total_tickets"] - backlog["stuck_tickets"]
backlog = backlog.sort_values("stuck_tickets")
print("\n--- Backlog by ticket type ---")
print(backlog)

print(f"\nINSIGHT: Every type has around {int(backlog['stuck_tickets'].mean())} "
      f"stuck tickets. The backlog is spread evenly - it's a capacity "
      f"problem, not one bad category.")

plt.figure(figsize=(8, 5))
plt.barh(backlog.index, backlog["resolved_tickets"],
         color="steelblue", label="Resolved")
plt.barh(backlog.index, backlog["stuck_tickets"],
         left=backlog["resolved_tickets"], color="indianred", label="Unresolved")
plt.title("Resolved vs Unresolved Tickets by Type")
plt.xlabel("Number of tickets")
plt.legend()
plt.tight_layout()
plt.savefig("charts/05_backlog_by_type.png")
plt.close()

print("\n\nAll charts saved to the charts/ folder.")
