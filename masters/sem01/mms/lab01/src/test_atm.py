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
