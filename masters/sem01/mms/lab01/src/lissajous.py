"""Lab 1, task 1.1.1: Lissajous figures of the first and second rank."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np

FIGURES_DIRECTORY = Path(__file__).resolve().parent.parent / "fig"


def lissajous(
    time: np.ndarray,
    omega_x: float,
    omega_y: float,
    phase_difference: float = 0.0,
) -> tuple[np.ndarray, np.ndarray]:
    """Return x = cos(omega_x t + phase), y = cos(omega_y t) with unit amplitudes."""
    return (
        np.cos(omega_x * time + phase_difference),
        np.cos(omega_y * time),
    )


def draw_rank(rank: int, filename: str) -> None:
    """Save figures of a given rank for six phase differences."""
    phases = [0, np.pi / 6, np.pi / 4, np.pi / 2, 3 * np.pi / 4, np.pi]
    phase_titles = ["0", "π/6", "π/4", "π/2", "3π/4", "π"]
    time = np.linspace(0, 2 * np.pi, 2800)

    figure, axes = plt.subplots(2, 3, figsize=(10.2, 6.8), constrained_layout=True)
    for axis, phase, phase_title in zip(axes.flat, phases, phase_titles):
        x_value, y_value = lissajous(time, float(rank), 1.0, phase)
        axis.plot(x_value, y_value, linewidth=1.8)
        axis.set_title(f"Δφ = {phase_title}")
        axis.set_xlim(-1.1, 1.1)
        axis.set_ylim(-1.1, 1.1)
        axis.set_aspect("equal", adjustable="box")
        axis.set_xlabel("x(t)")
        axis.set_ylabel("y(t)")
        axis.grid(alpha=0.18)

    figure.suptitle(f"Фігури Лісажу, ω₁/ω₂ = {rank}", fontsize=15)
    figure.savefig(FIGURES_DIRECTORY / filename, dpi=180)
    plt.close(figure)


def draw_near_equal_frequencies() -> None:
    """Compare short and long observation for an irrational frequency ratio."""
    frequency_ratio = 1 + np.sqrt(2) / 100
    durations = [4 * np.pi, 200 * np.pi]
    titles = [
        "Коротке спостереження: 2 періоди",
        "Тривале спостереження: 100 періодів",
    ]
    figure, axes = plt.subplots(1, 2, figsize=(10.6, 4.8), constrained_layout=True)

    for axis, duration, title in zip(axes, durations, titles):
        time = np.linspace(0, duration, 120000 if duration > 100 else 4000)
        x_value, y_value = lissajous(time, frequency_ratio, 1.0)
        axis.plot(x_value, y_value, linewidth=0.65 if duration > 100 else 1.7)
        axis.set(xlim=(-1.08, 1.08), ylim=(-1.08, 1.08), xlabel="x(t)", ylabel="y(t)")
        axis.set_aspect("equal", adjustable="box")
        axis.set_title(title, fontsize=11)
        axis.grid(alpha=0.16)

    figure.suptitle(f"Близькі частоти: ω₁/ω₂ = {frequency_ratio:.6f}", fontsize=14)
    figure.savefig(FIGURES_DIRECTORY / "lissajous_near_equal.png", dpi=180)
    plt.close(figure)


def main() -> None:
    FIGURES_DIRECTORY.mkdir(parents=True, exist_ok=True)
    draw_rank(1, "lissajous_rank1.png")
    draw_rank(2, "lissajous_rank2.png")
    draw_near_equal_frequencies()
    print(f"saved figures to\t{FIGURES_DIRECTORY}")


if __name__ == "__main__":
    main()
