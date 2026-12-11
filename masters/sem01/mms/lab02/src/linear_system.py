"""Lab 2, task 2.1.1: transfer function G(p) = (p^2 - p + 1) / (5p^3 + 7p^2 + p + 1)."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np
from scipy import signal
from scipy.integrate import solve_ivp

ROOT_DIRECTORY = Path(__file__).resolve().parent.parent
FIGURES_DIRECTORY = ROOT_DIRECTORY / "fig"
OUTPUT_DIRECTORY = ROOT_DIRECTORY / "out"

NUMERATOR = [1.0, -1.0, 1.0]
DENOMINATOR = [5.0, 7.0, 1.0, 1.0]
HARMONIC_FREQUENCY = 0.5
TIME = np.linspace(0, 600, 60001)


def describe_zpk(system: signal.TransferFunction) -> list[str]:
    """Return zpk form and stability verdict as report lines."""
    zeros, poles, gain = signal.tf2zpk(NUMERATOR, DENOMINATOR)
    is_stable = bool(np.all(poles.real < 0))
    lines = [f"gain\t{gain:.4f}"]
    lines += [f"zero\t{zero.real:+.5f} {zero.imag:+.5f}j" for zero in zeros]
    lines += [f"pole\t{pole.real:+.5f} {pole.imag:+.5f}j" for pole in poles]
    lines.append(f"static gain G(0)\t{system.num[-1] / system.den[-1]:.4f}")
    lines.append(f"stable\t{is_stable}")

    powers = np.arange(len(DENOMINATOR) - 1, -1, -1)
    substituted = np.array(DENOMINATOR) * 1j**powers
    alternation = [
        (root.real, name)
        for name, part in [("X", substituted.real), ("Y", substituted.imag)]
        for root in np.roots(np.trim_zeros(part, "f"))
        if abs(root.imag) < 1e-9 and root.real >= -1e-12
    ]
    order = " < ".join(f"{name}({value:.4f})" for value, name in sorted(alternation))
    lines.append(f"root alternation\t{order}")
    return lines


def plot_time_responses(system: signal.TransferFunction) -> None:
    """Save impulse and step responses."""
    impulse_time, impulse_output = signal.impulse(system, T=TIME)
    step_time, step_output = signal.step(system, T=TIME)

    figure, axes = plt.subplots(
        2,
        1,
        figsize=(9.0, 6.4),
        sharex=True,
        constrained_layout=True,
    )
    axes[0].plot(impulse_time, impulse_output, linewidth=1.6)
    axes[0].set(ylabel="h(t)", title="Імпульсна характеристика")
    axes[1].plot(step_time, step_output, linewidth=1.6)
    axes[1].axhline(1.0, color="0.4", linestyle="--", linewidth=0.9)
    axes[1].set(xlabel="t, с", ylabel="c(t)", title="Перехідна функція")
    for axis in axes:
        axis.grid(alpha=0.2)
    figure.savefig(FIGURES_DIRECTORY / "time_responses.png", dpi=180)
    plt.close(figure)


def measure_harmonic_response(system: signal.TransferFunction) -> list[str]:
    """Fit steady-state output to a*sin + b*cos and compare with G(i*omega)."""
    harmonic_input = np.sin(HARMONIC_FREQUENCY * TIME)
    _, harmonic_output, _ = signal.lsim(system, harmonic_input, TIME)

    period = 2 * np.pi / HARMONIC_FREQUENCY
    steady_mask = TIME >= TIME[-1] - 3 * period
    design = np.column_stack(
        [
            np.sin(HARMONIC_FREQUENCY * TIME[steady_mask]),
            np.cos(HARMONIC_FREQUENCY * TIME[steady_mask]),
        ]
    )
    (sine_part, cosine_part), *_ = np.linalg.lstsq(
        design,
        harmonic_output[steady_mask],
        rcond=None,
    )
    measured_gain = np.hypot(sine_part, cosine_part)
    measured_phase = np.degrees(np.arctan2(cosine_part, sine_part))

    _, response = signal.freqresp(system, w=[HARMONIC_FREQUENCY])
    theoretical_gain = np.abs(response[0])
    theoretical_phase = np.degrees(np.angle(response[0]))

    figure, axis = plt.subplots(figsize=(9.0, 4.2), constrained_layout=True)
    axis.plot(TIME, harmonic_input, linewidth=1.2, label="u(t) = sin(0.5t)")
    axis.plot(TIME, harmonic_output, linewidth=1.6, label="y(t)")
    axis.set(xlabel="t, с", xlim=(0, TIME[-1]))
    axis.legend(loc="upper right")
    axis.grid(alpha=0.2)
    figure.savefig(FIGURES_DIRECTORY / "harmonic_response.png", dpi=180)
    plt.close(figure)

    return [
        f"omega\t{HARMONIC_FREQUENCY}",
        f"measured gain\t{measured_gain:.5f}",
        f"theoretical gain\t{theoretical_gain:.5f}",
        f"measured phase, deg\t{measured_phase:.3f}",
        f"theoretical phase, deg\t{theoretical_phase:.3f}",
    ]


def plot_frequency_characteristics(system: signal.TransferFunction) -> list[str]:
    """Save Nyquist plot and Bode diagram, return extrema of the magnitude."""
    frequencies = np.logspace(-3, 2, 4000)
    _, response = signal.freqresp(system, w=frequencies)
    magnitude = np.abs(response)
    phase = np.degrees(np.unwrap(np.angle(response)))

    figure, axis = plt.subplots(figsize=(7.4, 6.0), constrained_layout=True)
    axis.plot(response.real, response.imag, linewidth=1.6, label="ω > 0")
    axis.plot(
        response.real,
        -response.imag,
        linewidth=1.0,
        linestyle="--",
        label="ω < 0",
    )
    axis.plot(-1, 0, "r+", markersize=12)
    axis.axhline(0, color="0.3", linewidth=0.8)
    axis.axvline(0, color="0.3", linewidth=0.8)
    axis.set(xlabel="Re G(iω)", ylabel="Im G(iω)")
    axis.set_aspect("equal", adjustable="datalim")
    axis.legend()
    axis.grid(alpha=0.2)
    figure.savefig(FIGURES_DIRECTORY / "nyquist.png", dpi=180)
    plt.close(figure)

    figure, axes = plt.subplots(
        2,
        1,
        figsize=(9.0, 6.4),
        sharex=True,
        constrained_layout=True,
    )
    axes[0].semilogx(frequencies, 20 * np.log10(magnitude), linewidth=1.6)
    axes[0].set(ylabel="|G(iω)|, дБ", title="АЧХ")
    axes[1].semilogx(frequencies, phase, linewidth=1.6)
    axes[1].set(xlabel="ω, рад/с", ylabel="arg G(iω), °", title="ФЧХ")
    for axis in axes:
        axis.grid(alpha=0.2, which="both")
    figure.savefig(FIGURES_DIRECTORY / "bode.png", dpi=180)
    plt.close(figure)

    peak_index = int(np.argmax(magnitude))
    return [
        f"resonance omega\t{frequencies[peak_index]:.4f}",
        f"resonance magnitude\t{magnitude[peak_index]:.4f}",
        f"resonance magnitude, db\t{20 * np.log10(magnitude[peak_index]):.3f}",
        f"phase at omega=100, deg\t{phase[-1]:.2f}",
        f"magnitude at omega=100\t{magnitude[-1]:.5f}",
    ]


def compare_with_differential_equation(system: signal.TransferFunction) -> list[str]:
    """Solve 5z''' + 7z'' + z' + z = u, y = z'' - z' + z and compare with lsim."""
    inputs = {
        "step": lambda time: 1.0,
        "sine": lambda time: np.sin(HARMONIC_FREQUENCY * time),
    }
    lines = []
    figure, axes = plt.subplots(
        1,
        2,
        figsize=(10.4, 4.0),
        constrained_layout=True,
    )
    for axis, (name, input_function) in zip(axes, inputs.items()):

        def right_hand_side(time: float, state: np.ndarray) -> list[float]:
            """Phase-variable form of the auxiliary equation."""
            position, velocity, acceleration = state
            jerk = (input_function(time) - 7 * acceleration - velocity - position) / 5
            return [velocity, acceleration, jerk]

        solution = solve_ivp(
            right_hand_side,
            (TIME[0], TIME[-1]),
            [0.0, 0.0, 0.0],
            t_eval=TIME,
            rtol=1e-10,
            atol=1e-12,
        )

        position, velocity, acceleration = solution.y
        equation_output = acceleration - velocity + position

        input_values = np.array([input_function(time) for time in TIME])
        _, transfer_output, _ = signal.lsim(system, input_values, TIME)
        deviation = np.max(np.abs(equation_output - transfer_output))
        lines.append(f"{name}: max |y_ode - y_tf|\t{deviation:.3e}")

        axis.plot(TIME, transfer_output, linewidth=2.4, label="передатна функція")
        axis.plot(
            TIME,
            equation_output,
            linewidth=1.2,
            linestyle="--",
            label="диференційне рівняння",
        )
        axis.set(xlabel="t, с", ylabel="y(t)")
        axis.legend()
        axis.grid(alpha=0.2)
    axes[0].set_title("Вхід 1(t)")
    axes[1].set_title("Вхід sin(0.5t)")
    figure.savefig(FIGURES_DIRECTORY / "ode_comparison.png", dpi=180)
    plt.close(figure)
    return lines


def main() -> None:
    FIGURES_DIRECTORY.mkdir(parents=True, exist_ok=True)
    OUTPUT_DIRECTORY.mkdir(parents=True, exist_ok=True)
    system = signal.TransferFunction(NUMERATOR, DENOMINATOR)

    plot_time_responses(system)
    sections = {
        "zpk": describe_zpk(system),
        "harmonic response": measure_harmonic_response(system),
        "frequency characteristics": plot_frequency_characteristics(system),
        "differential equation": compare_with_differential_equation(system),
    }
    report = "\n".join(
        f"{title}\n" + "\n".join(f"\t{line}" for line in lines)
        for title, lines in sections.items()
    )
    (OUTPUT_DIRECTORY / "linear_system.txt").write_text(f"{report}\n", encoding="utf-8")
    print(report)


if __name__ == "__main__":
    main()
