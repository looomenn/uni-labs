import csv
import math
import matplotlib.pyplot as plt

X = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
Y = [5, 7, 12, 13, 16, 32, 18, 20, 24, 18, 26, 25]

TABLE_PATH = "table.csv"
PLOT_PATH = "preview.png"

def mean(value: list) -> float:
    """Computes the mean of a list of numbers."""
    return sum(value) / len(value)


def covariance(x: list, y: list) -> float:
    """Computes the covariance between two lists of numbers."""
    mx, my = mean(x), mean(y)
    divisor = len(x) - 1
    dividend = sum(
        (xi - mx) * (yi - my) for xi, yi in zip(x, y, strict=True)
    )
    return dividend / divisor


def dispersion(x: list) -> float:
    """Computes the variance of a list of numbers."""
    mx = mean(x)
    divisor = len(x) - 1
    dividend = sum((xi - mx) ** 2 for xi in x)
    return dividend / divisor


def fit(x: list, y: list) -> tuple:
    """Computes the coefficients of the linear regression line."""
    a = covariance(x, y) / dispersion(x)
    b = mean(y) - a * mean(x)
    return a, b


def predict(x: list, a: float, b: float) -> list:
    """Predicts the value of y for a given x using the linear regression line."""
    return [a * xi + b for xi in x]


def r_squared(y: list, y_pred: list) -> float:
    """Computes the coefficient of determination (R^2)."""
    my = mean(y)
    dividend = sum(
        (yp - my) ** 2 for yp in y_pred
    )
    divisor = sum(
        (yi - my) ** 2 for yi in y
    )
    return dividend / divisor


def approx_error(y: list, y_pred: list) -> float:
    """Computes the average percentage error between actual and predicted values."""
    sum_error = sum(
        abs((yi - yp) / yi) for yi, yp in zip(y, y_pred, strict=True)
    )
    return sum_error / len(y) * 100


def save_csv(
    path: str, header: list, rows: list, encoding: str = "utf-8-sig"
) -> None:
    """Writes a header and rows to a CSV file."""
    with open(path, "w", newline="", encoding=encoding) as file:
        writer = csv.writer(file)
        writer.writerow(header)
        writer.writerows(rows)
 
 
def save_table(path: str, x: list, y: list, y_pred: list) -> None:
    """Saves the intermediate values of the regression as a table for the report."""
    header = ["x", "y", "y*", "y - y*", "|y - y*|/y"]
    rows = [
        [xi, yi, f"{yp:.4f}", f"{yi - yp:.4f}", f"{abs((yi - yp) / yi):.4f}"]
        for xi, yi, yp in zip(x, y, y_pred, strict=True)
    ]
    save_csv(path, header, rows)


def save_plot(path: str, x: list, y: list, y_pred: list, label: str) -> None:
    """Draws the observations with the regression line and saves the figure."""
    fig, ax = plt.subplots(figsize=(8, 4.5))
 
    ax.plot(x, y_pred, color="#c0392b", linewidth=2, label=label, zorder=2)
    ax.scatter(x, y, color="#1f4e79", s=38, label="Спостереження", zorder=3)
 
    ax.set_xlabel("Місяць від початку дії політики безпеки")
    ax.set_ylabel("Кількість попереджених атак")
    ax.set_title("Динаміка кількості попереджених атак")
 
    ax.set_xticks(x)
    ax.set_xlim(min(x) - 0.5, max(x) + 0.5)
    ax.set_ylim(0, max(y) + 4)
    ax.grid(axis="y", alpha=0.3)
    ax.legend()
 
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def main():
    a, b = fit(X, Y)
    y_pred = predict(X, a, b)
    r2 = r_squared(Y, y_pred)
    err = approx_error(Y, y_pred)
    equation = f"y* = {a:.3f}x + {b:.3f}"

    print("Середні значення:")
    print(f"\tx̄ = {mean(X):.4f}\n\tȳ = {mean(Y):.4f}")

    print("\nДисперсія та коваріація:")
    print(f"\tDx = {dispersion(X):.4f}\n\tcov(x,y) = {covariance(X, Y):.4f}")

    print("\nКоефіцієнти регресії:")
    print(f"\ta = {a:.4f}\n\tb = {b:.4f}")

    print(f"\nРівняння: {equation}")

    print("\nПоказники якості апроксимації:")
    print(f"\tR² = {r2:.4f}\n\tA = {err:.2f}%")

    print(f"\nТренд: {'зростаючий' if a > 0 else 'спадаючий'}")

    try:
        from scipy.stats import linregress
    except ImportError:
        print("scipy не встановлено, перехресну перевірку пропущено")
    else:
        ref = linregress(X, Y)
        ok = math.isclose(a, ref.slope) and math.isclose(b, ref.intercept)
        print(
            f"\nscipy.linregress:\n\ta = {ref.slope:.4f}, b = {ref.intercept:.4f},"
            f"\n\tR² = {ref.rvalue**2:.4f} -> {'збігається' if ok else 'РОЗБІЖНІСТЬ'}"
        )

    save_table(TABLE_PATH, X, Y, y_pred)
    save_plot(PLOT_PATH, X, Y, y_pred, f"{equation}  (R² = {r2:.3f})")

    print("\nЗбережено:")
    print(f"\t{TABLE_PATH}\n\t{PLOT_PATH}")

if __name__ == "__main__":
    main()
