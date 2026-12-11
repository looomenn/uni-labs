"""Lab 1, task 1.1.1: Chebyshev polynomial of the first kind T5(x)."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np
from scipy.special import eval_chebyt

FIGURES_DIRECTORY = Path(__file__).resolve().parent.parent / "fig"
ORDER = 5


def main() -> None:
    FIGURES_DIRECTORY.mkdir(parents=True, exist_ok=True)
    x_value = np.linspace(-1.0, 1.0, 1201)
    polynomial_value = eval_chebyt(ORDER, x_value)
    analytic_value = 16 * x_value**5 - 20 * x_value**3 + 5 * x_value
    difference = np.max(np.abs(polynomial_value - analytic_value))

    figure, axis = plt.subplots(figsize=(8.6, 4.8), constrained_layout=True)
    axis.plot(x_value, polynomial_value, linewidth=2.0, label="T₅(x)")
    axis.axhline(0, color="0.3", linewidth=0.8)
    axis.axvline(0, color="0.3", linewidth=0.8)
    axis.set(xlim=(-1, 1), ylim=(-1.15, 1.15), xlabel="x", ylabel="T₅(x)")
    axis.set_title("Поліном Чебишева п'ятого порядку")
    axis.grid(alpha=0.2)
    axis.legend()
    figure.savefig(FIGURES_DIRECTORY / "chebyshev_t5.png", dpi=180)
    plt.close(figure)

    print(f"max |scipy - formula|\t{difference:.3e}")
    print(f"min T5 on [-1, 1]\t{polynomial_value.min():.6f}")
    print(f"max T5 on [-1, 1]\t{polynomial_value.max():.6f}")


if __name__ == "__main__":
    main()
