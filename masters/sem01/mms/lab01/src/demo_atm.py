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
