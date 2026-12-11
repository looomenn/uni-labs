"""Lab 2, task 2.1.2: controllable and observable canonical forms."""

import matplotlib.pyplot as plt
import numpy as np
from scipy import signal

from linear_system import (
    DENOMINATOR,
    FIGURES_DIRECTORY,
    HARMONIC_FREQUENCY,
    NUMERATOR,
    OUTPUT_DIRECTORY,
    TIME,
)


def controllable_form(
    numerator: np.ndarray,
    denominator: np.ndarray,
) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Build the controllable canonical form, integrators numbered left to right."""
    order = len(denominator) - 1
    leading = denominator[0]
    monic_denominator = denominator / leading
    padded_numerator = np.zeros(order)
    padded_numerator[order - len(numerator) :] = numerator / leading

    state_matrix = np.eye(order, k=-1)
    state_matrix[0, :] = -monic_denominator[1:]
    input_matrix = np.zeros((order, 1))
    input_matrix[0, 0] = 1.0
    output_matrix = padded_numerator.reshape(1, order)
    return state_matrix, input_matrix, output_matrix, np.zeros((1, 1))


def format_matrix(name: str, matrix: np.ndarray) -> list[str]:
    """Format matrix rows with tab separators."""
    rows = ["\t".join(f"{value:+.2f}" for value in row) for row in matrix]
    return [f"{name}"] + [f"\t{row}" for row in rows]


def main() -> None:
    numerator = np.array(NUMERATOR)
    denominator = np.array(DENOMINATOR)
    original = signal.TransferFunction(numerator, denominator)

    a_c, b_c, c_c, d_c = controllable_form(numerator, denominator)
    a_o, b_o, c_o, d_o = a_c.T, c_c.T, b_c.T, d_c
    forms = {
        "controllable": signal.StateSpace(a_c, b_c, c_c, d_c),
        "observable": signal.StateSpace(a_o, b_o, c_o, d_o),
    }

    lines = []
    for name, form in forms.items():
        lines.append(f"{name} form")
        lines += [f"\t{line}" for line in format_matrix("A", form.A)]
        lines += [f"\t{line}" for line in format_matrix("B", form.B)]
        lines += [f"\t{line}" for line in format_matrix("C", form.C)]
        form_numerator, form_denominator = signal.ss2tf(form.A, form.B, form.C, form.D)
        lines.append(f"\tnumerator\t{np.round(form_numerator[0], 6).tolist()}")
        lines.append(f"\tdenominator\t{np.round(form_denominator, 6).tolist()}")

    inputs = {
        "step": np.ones_like(TIME),
        "sine": np.sin(HARMONIC_FREQUENCY * TIME),
    }
    figure, axes = plt.subplots(1, 2, figsize=(10.4, 4.0), constrained_layout=True)
    for axis, (input_name, input_values) in zip(axes, inputs.items()):
        _, reference_output, _ = signal.lsim(original, input_values, TIME)
        axis.plot(TIME, reference_output, linewidth=3.0, label="G(p)")
        for (form_name, form), style in zip(forms.items(), ["--", ":"]):
            _, form_output, _ = signal.lsim(form, input_values, TIME)
            deviation = np.max(np.abs(form_output - reference_output))
            lines.append(f"{input_name}, {form_name}: max |y - y_tf|\t{deviation:.3e}")
            label = "КФК" if form_name == "controllable" else "КФС"
            axis.plot(TIME, form_output, linewidth=1.4, linestyle=style, label=label)
        axis.set(xlabel="t, с", ylabel="y(t)")
        axis.legend()
        axis.grid(alpha=0.2)
    axes[0].set_title("Вхід 1(t)")
    axes[1].set_title("Вхід sin(0.5t)")
    figure.savefig(FIGURES_DIRECTORY / "canonical_forms.png", dpi=180)
    plt.close(figure)

    report = "\n".join(lines)
    (OUTPUT_DIRECTORY / "realization.txt").write_text(f"{report}\n", encoding="utf-8")
    print(report)


if __name__ == "__main__":
    main()
