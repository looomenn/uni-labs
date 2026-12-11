#show figure.where(kind: "listing"): set figure(supplement: [Лістинг])
#show figure.where(kind: "listing-continued"): set figure.caption(position: top)

#heading(numbering: none, level: 1)[Додаток А. Програмний код побудови фігур Лісажу та полінома Чебишева]

#counter(figure.where(kind: "listing")).update(0)
#show figure.where(kind: "listing"): set figure(numbering: (n) => [А.#n])

#figure(
  caption: [Побудова фігур Лісажу],
  kind: "listing",
```python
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
```
) <lst-lissajous>

#figure(
  caption: [Продовження лістингу #ref(<lst-lissajous>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Кінець лістингу #ref(<lst-lissajous>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Побудова полінома Чебишева п'ятого порядку],
  kind: "listing",
```python
"""Lab 1, task 1.1.1: Chebyshev polynomial of the first kind T5(x)."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np
from scipy.special import eval_chebyt

FIGURES_DIRECTORY = Path(__file__).resolve().parent.parent / "fig"
ORDER = 5
```
) <lst-chebyshev>

#figure(
  caption: [Кінець лістингу #ref(<lst-chebyshev>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)


#heading(numbering: none, level: 1)[Додаток Б. Програмний код побудови годографа Михайлова]

#counter(figure.where(kind: "listing")).update(0)
#show figure.where(kind: "listing"): set figure(numbering: (n) => [Б.#n])

#figure(
  caption: [Годограф Михайлова для варіанта 1],
  kind: "listing",
```python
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
```
) <lst-mikhailov>

#figure(
  caption: [Продовження лістингу #ref(<lst-mikhailov>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-mikhailov>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Кінець лістингу #ref(<lst-mikhailov>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Приклад стійкої системи третього порядку],
  kind: "listing",
```python
"""Lab 1, control question 2: stable third-order system D(p) = (p+1)(p+2)(p+3)."""

from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np

FIGURES_DIRECTORY = Path(__file__).resolve().parent.parent / "fig"
```
) <lst-control-stability>

#figure(
  caption: [Кінець лістингу #ref(<lst-control-stability>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)


#heading(numbering: none, level: 1)[Додаток В. Програмний код моделі банкомата]

#counter(figure.where(kind: "listing")).update(0)
#show figure.where(kind: "listing"): set figure(numbering: (n) => [В.#n])

#figure(
  caption: [Модель банкомата],
  kind: "listing",
```python
"""Lab 1, task 1.1.3: console ATM model with states a0..a13 from the lab scheme.

Money is stored in kopiykas as int to avoid float rounding.
Test cards: type 1 with code 1234 or 4321, type 2 with code 2468.
"""

import random
from collections.abc import Callable
from dataclasses import dataclass, field

InputFunction = Callable[[str], str]
OutputFunction = Callable[[str], None]
SUPPORTED_CARDS = {1: frozenset({1234, 4321}), 2: frozenset({2468})}
MAX_PIN_ATTEMPTS = 3


def format_hryvnias(amount_kopiykas: int) -> str:
    """Format an amount in kopiykas as hryvnias with two decimals."""
    return f"{amount_kopiykas // 100},{amount_kopiykas % 100:02d} грн"
```
) <lst-atm>

#figure(
  caption: [Продовження лістингу #ref(<lst-atm>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
@dataclass
class ATM:
    balance_kopiykas: int
    supported_cards: dict[int, frozenset[int]] = field(
        default_factory=lambda: SUPPORTED_CARDS.copy()
    )
    max_pin_attempts: int = MAX_PIN_ATTEMPTS

    def __post_init__(self) -> None:
        if self.balance_kopiykas < 0:
            raise ValueError("balance must not be negative")
        if self.max_pin_attempts < 1:
            raise ValueError("pin attempts must be positive")

    def run(
        self,
        input_fn: InputFunction = input,
        output_fn: OutputFunction = print,
    ) -> None:
        """Serve one card session from a0 to a10, a12 or a13."""
        output_fn("[a0] Вставте картку.")
        try:
            card_type = int(input_fn("Тип картки (ціле число): ").strip())
        except ValueError:
            output_fn("[a13] Тип картки не підтримується.")
            return
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-atm>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
        # a1: card recognised, a13: unsupported card type
        if card_type not in self.supported_cards:
            output_fn("[a13] Тип картки не підтримується.")
            return
        output_fn("[a1] Тип картки розпізнано.")

        # a2, a3: pin input and check, a11: retry, a12: card blocked
        authenticated = False
        for attempt in range(1, self.max_pin_attempts + 1):
            raw_pin = input_fn("[a2] Введіть числовий код: ").strip()
            try:
                pin = int(raw_pin)
            except ValueError:
                pin = None
            if pin in self.supported_cards[card_type]:
                authenticated = True
                output_fn("[a3] Код правильний.")
                break
            if attempt < self.max_pin_attempts:
                output_fn(
                    f"[a11] Код неправильний. "
                    f"Повторіть ({attempt}/{self.max_pin_attempts})."
                )
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-atm>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
        if not authenticated:
            output_fn("[a12] Код неправильний. Картку заблоковано.")
            return

        while True:
            # a4: menu
            output_fn("[a4] Меню: 1 — стан рахунку; 2 — зняття грошей; 3 — вихід.")
            action = input_fn("Оберіть операцію: ").strip()

            if action == "1":
                # a5: show balance and return to the menu
                output_fn(f"[a5] Залишок: {format_hryvnias(self.balance_kopiykas)}")
            elif action == "2":
                # a6: amount in whole hryvnias
                raw_amount = input_fn("[a6] Сума зняття (ціле число гривень): ").strip()
                try:
                    amount_hryvnias = int(raw_amount)
                except ValueError:
                    output_fn("[a6] Помилка: введіть цілу кількість гривень.")
                    continue
                if amount_hryvnias <= 0:
                    output_fn("[a6] Сума має бути додатною.")
                    continue
```
)

#figure(
  caption: [Кінець лістингу #ref(<lst-atm>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
                withdrawal_kopiykas = amount_hryvnias * 100
                # a7: check that the balance is sufficient
                if withdrawal_kopiykas > self.balance_kopiykas:
                    # a9: insufficient funds
                    output_fn("[a9] Недостатньо грошей на рахунку.")
                    continue
                # a8: dispense money and update the balance
                self.balance_kopiykas -= withdrawal_kopiykas
                output_fn(
                    f"[a8] Видано: {format_hryvnias(withdrawal_kopiykas)}. "
                    f"Залишок: {format_hryvnias(self.balance_kopiykas)}"
                )
            elif action == "3":
                # a10: end of session
                output_fn("[a10] Дякуємо за використання банкомата!")
                return
            else:
                output_fn("[a4] Невідома операція. Повторіть вибір.")


def main() -> None:
    # a0: random starting balance from 500.00 to 1500.00 hryvnias
    initial_balance = random.randint(50_000, 150_000)
    atm = ATM(balance_kopiykas=initial_balance)
    atm.run()


if __name__ == "__main__":
    main()
```
)

#figure(
  caption: [Демонстрація роботи банкомата],
  kind: "listing",
```python
"""Lab 1: reproducible ATM sessions for the report."""

from pathlib import Path

from atm import ATM

OUTPUT_DIRECTORY = Path(__file__).resolve().parent.parent / "out"


def record_case(title: str, *responses: str) -> str:
    """Run one scripted session and return its transcript."""
    answers = iter(responses)
    lines = [title, "=" * len(title)]

    def scripted_input(prompt: str) -> str:
        """Answer the next prompt from the script and log it."""
        response = next(answers)
        lines.append(f"{prompt}{response}")
        return response

    model = ATM(balance_kopiykas=100_050)
    model.run(input_fn=scripted_input, output_fn=lines.append)
    lines.append(f"Підсумковий баланс: {model.balance_kopiykas} коп.")
    return "\n".join(lines)
```
) <lst-demo-atm>

#figure(
  caption: [Продовження лістингу #ref(<lst-demo-atm>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
def main() -> None:
    OUTPUT_DIRECTORY.mkdir(parents=True, exist_ok=True)
    demonstrations = [
        record_case(
            "1. Успішне зняття, перегляд балансу, недостатньо коштів",
            "1",
            "1234",
            "1",
            "2",
            "50",
            "1",
            "2",
            "2000",
            "3",
        ),
        record_case("2. Непідтримуваний тип картки", "9"),
        record_case(
            "3. Три неправильні коди, блокування",
```
)

#figure(
  caption: [Кінець лістингу #ref(<lst-demo-atm>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
            "1",
            "0000",
            "1111",
            "2222",
        ),
        record_case(
            "4. Повторна спроба вводу коду",
            "2",
            "0000",
            "2468",
            "3",
        ),
    ]
    log = "\n\n".join(demonstrations) + "\n"
    (OUTPUT_DIRECTORY / "atm_demonstration.txt").write_text(log, encoding="utf-8")
    print(log)


if __name__ == "__main__":
    main()
```
)

#figure(
  caption: [Перевірка моделі банкомата],
  kind: "listing",
```python
"""Lab 1: unit tests for ATM state transitions."""

import unittest

from atm import ATM


def simulate(*responses: str, initial_balance: int = 100_050) -> tuple[ATM, str]:
    """Run a session with scripted user answers and return the ATM and its log."""
    responses_iterator = iter(responses)
    messages: list[str] = []

    def input_script(prompt: str) -> str:
        """Answer the next prompt from the script and log it."""
        value = next(responses_iterator)
        messages.append(f"{prompt}{value}")
        return value

    atm = ATM(balance_kopiykas=initial_balance)
    atm.run(input_fn=input_script, output_fn=messages.append)
    return atm, "\n".join(messages)
```
) <lst-test-atm>

#figure(
  caption: [Продовження лістингу #ref(<lst-test-atm>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
class ATMTests(unittest.TestCase):
    def test_successful_withdrawal_and_balance(self) -> None:
        atm, log = simulate("1", "1234", "1", "2", "50", "1", "3")
        self.assertEqual(atm.balance_kopiykas, 95_050)
        self.assertIn("[a5] Залишок: 1000,50 грн", log)
        self.assertIn("[a8] Видано: 50,00 грн", log)
        self.assertIn("[a5] Залишок: 950,50 грн", log)
        self.assertIn("[a10]", log)

    def test_not_enough_money(self) -> None:
        atm, log = simulate("1", "1234", "2", "2000", "3")
        self.assertIn("[a9]", log)
        self.assertEqual(atm.balance_kopiykas, 100_050)

    def test_unsupported_card(self) -> None:
        atm, log = simulate("9")
        self.assertIn("[a13]", log)
        self.assertEqual(atm.balance_kopiykas, 100_050)
```
)

#figure(
  caption: [Кінець лістингу #ref(<lst-test-atm>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
    def test_wrong_pin_blocks_card(self) -> None:
        atm, log = simulate("1", "0000", "1111", "2222")
        self.assertEqual(log.count("[a11]"), 2)
        self.assertIn("[a12]", log)
        self.assertEqual(atm.balance_kopiykas, 100_050)

    def test_pin_retry_then_success(self) -> None:
        atm, log = simulate("1", "0000", "1234", "3")
        self.assertIn("[a11]", log)
        self.assertIn("[a3] Код правильний", log)
        self.assertIn("[a10]", log)

    def test_invalid_amount_does_not_change_balance(self) -> None:
        atm, log = simulate("1", "1234", "2", "-10", "2", "abc", "3")
        self.assertIn("[a6] Сума має бути додатною", log)
        self.assertIn("[a6] Помилка", log)
        self.assertEqual(atm.balance_kopiykas, 100_050)


if __name__ == "__main__":
    unittest.main(verbosity=2)
```
)
