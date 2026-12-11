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
