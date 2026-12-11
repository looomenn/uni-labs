"""Lab 1, control question 2: stable third-order system D(p) = (p+1)(p+2)(p+3)."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np

FIGURES_DIRECTORY = Path(__file__).resolve().parent.parent / "fig"


def main() -> None:
    FIGURES_DIRECTORY.mkdir(parents=True, exist_ok=True)
    omega = np.linspace(0.0, 100.0, 150001)
    values = (6.0 - 6.0 * omega**2) + 1j * (11.0 * omega - omega**3)
    phases_degrees = np.degrees(np.unwrap(np.angle(values)))

    figure, axis = plt.subplots(figsize=(8.5, 4.6), constrained_layout=True)
    axis.plot(omega, phases_degrees, linewidth=1.8, label="Δarg D(iω)")
    axis.axhline(270, linestyle="--", color="0.4", label="Граничне значення +270°")
    axis.set(xlabel="ω", ylabel="Розгорнутий аргумент, градуси", ylim=(-5, 290))
    axis.set_xscale("symlog", linthresh=1.0)
    axis.grid(alpha=0.2)
    axis.set_title("Стійка система 3-го порядку: приклад")
    axis.legend()
    figure.savefig(FIGURES_DIRECTORY / "control_stable_phase.png", dpi=180)
    plt.close(figure)

    roots = np.sort(np.roots([1, 6, 11, 6]))
    print(f"phase change at omega=100, deg\t{phases_degrees[-1]:.3f}")
    print(f"roots\t{roots.tolist()}")


if __name__ == "__main__":
    main()
