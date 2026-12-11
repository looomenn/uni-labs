"""Lab 1, task 1.1.2: Mikhailov criterion for D(p) = p^7 + 5p^6 + 7p^3 + p + 1."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np

ROOT_DIRECTORY = Path(__file__).resolve().parent.parent
FIGURES_DIRECTORY = ROOT_DIRECTORY / "fig"
OUTPUT_DIRECTORY = ROOT_DIRECTORY / "out"

ORDER = 7
COEFFICIENTS = np.array([1, 5, 0, 0, 7, 0, 1, 1], dtype=float)


def characteristic_polynomial(omega: np.ndarray) -> np.ndarray:
    """Evaluate D(i*omega) from its real and imaginary parts."""
    real_part = 1.0 - 5.0 * omega**6
    imaginary_part = omega - 7.0 * omega**3 - omega**7
    return real_part + 1j * imaginary_part


def draw_hodograph() -> None:
    """Save the hodograph and its zoom near the origin."""
    omega = np.linspace(0, 1.5, 6000)
    values = characteristic_polynomial(omega)
    figure, axes = plt.subplots(1, 2, figsize=(11.0, 4.7), constrained_layout=True)

    axes[0].plot(values.real, values.imag, linewidth=1.8)
    axes[0].scatter([1], [0], marker="o", s=35, zorder=4)
    axes[0].annotate("ω = 0", xy=(1, 0), xytext=(6, 8), textcoords="offset points")
    axes[0].set_title("Годограф, 0 ≤ ω ≤ 1.5")

    near_omega = np.linspace(0, 0.85, 2500)
    near_values = characteristic_polynomial(near_omega)
    axes[1].plot(near_values.real, near_values.imag, linewidth=1.9)
    offsets = {0.0: (-12, -22), 0.25: (-55, 8), 0.45: (-40, -19), 0.75: (9, -5)}
    for value, offset in offsets.items():
        point = characteristic_polynomial(np.array([value]))[0]
        axes[1].scatter([point.real], [point.imag], s=26, zorder=3)
        axes[1].annotate(
            f"ω={value:g}",
            (point.real, point.imag),
            xytext=offset,
            textcoords="offset points",
            fontsize=8,
        )
    axes[1].set_title("Поведінка біля початку координат")

    for axis in axes:
        axis.set_xlabel("Re D(iω)")
        axis.set_ylabel("Im D(iω)")
        axis.axhline(0, color="0.5", linewidth=0.8)
        axis.axvline(0, color="0.5", linewidth=0.8)
        axis.grid(alpha=0.20)
    figure.suptitle("Годограф Михайлова для варіанта №1", fontsize=14)
    figure.savefig(FIGURES_DIRECTORY / "mikhailov_hodograph.png", dpi=180)
    plt.close(figure)


def draw_argument() -> float:
    """Save the unwrapped argument of D(i*omega) and return its value at omega=100."""
    omega = np.linspace(0.0, 100.0, 150001)
    phase_degrees = np.degrees(np.unwrap(np.angle(characteristic_polynomial(omega))))

    figure, axis = plt.subplots(figsize=(9.0, 4.8), constrained_layout=True)
    axis.plot(omega, phase_degrees, linewidth=1.9, label="Δarg D(iω)")
    axis.axhline(-90, linestyle="--", color="0.4", label="Границя −90°")
    axis.set(xlabel="ω", ylabel="Розгорнутий аргумент, градуси")
    axis.set_xscale("symlog", linthresh=1.0)
    axis.set_xlim(0, 100)
    axis.set_ylim(-175, 40)
    axis.grid(alpha=0.2)
    axis.set_title("Фактичний приріст аргументу (потрібно +630°)")
    axis.legend(loc="upper right")
    figure.savefig(FIGURES_DIRECTORY / "mikhailov_argument.png", dpi=180)
    plt.close(figure)
    return float(phase_degrees[-1])


def main() -> None:
    FIGURES_DIRECTORY.mkdir(parents=True, exist_ok=True)
    OUTPUT_DIRECTORY.mkdir(parents=True, exist_ok=True)
    draw_hodograph()
    numerical_phase = draw_argument()

    roots = np.sort_complex(np.roots(COEFFICIENTS))
    unstable_roots = int(np.count_nonzero(roots.real > 1e-9))
    lines = [
        f"order\t{ORDER}",
        f"required phase change, deg\t{ORDER * 90}",
        f"phase change on [0, 100], deg\t{numerical_phase:.3f}",
        "limit phase change, deg\t-90",
        f"roots with re > 0\t{unstable_roots}",
        "roots",
    ]
    lines += [f"\t{root.real:+.6f} {root.imag:+.6f}j" for root in roots]
    report = "\n".join(lines)
    (OUTPUT_DIRECTORY / "mikhailov_summary.txt").write_text(
        f"{report}\n",
        encoding="utf-8",
    )
    print(report)


if __name__ == "__main__":
    main()
