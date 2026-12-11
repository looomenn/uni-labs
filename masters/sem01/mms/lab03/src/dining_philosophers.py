"""Lab 3, synthesis task 1: five dining philosophers taking both forks at once."""

import math
from pathlib import Path

from petri_net import PetriNet, Transition, render_dot

ROOT_DIRECTORY = Path(__file__).resolve().parent.parent
FIGURES_DIRECTORY = ROOT_DIRECTORY / "fig"
OUTPUT_DIRECTORY = ROOT_DIRECTORY / "out"

PHILOSOPHERS = 5


def build_net() -> tuple[PetriNet, tuple[int, ...]]:
    """Create places think/eat/fork for every philosopher and take/release pairs."""
    places = []
    for number in range(1, PHILOSOPHERS + 1):
        places += [f"think{number}", f"eat{number}", f"fork{number}"]

    transitions = []
    for number in range(1, PHILOSOPHERS + 1):
        left_fork = f"fork{number}"
        right_fork = f"fork{number % PHILOSOPHERS + 1}"
        transitions.append(
            Transition(
                f"take{number}",
                inputs={f"think{number}": 1, left_fork: 1, right_fork: 1},
                outputs={f"eat{number}": 1},
            )
        )
        transitions.append(
            Transition(
                f"release{number}",
                inputs={f"eat{number}": 1},
                outputs={f"think{number}": 1, left_fork: 1, right_fork: 1},
            )
        )

    initial = tuple(0 if place.startswith("eat") else 1 for place in places)
    return PetriNet(places, transitions), initial


def net_to_circular_dot(net: PetriNet, initial: tuple[int, ...]) -> str:
    """Place each philosopher on its own sector, forks between neighbours."""
    layout = {
        "think": (5.0, 0.0),
        "eat": (2.9, 0.0),
        "fork": (2.2, -0.5),
        "take": (3.9, -0.17),
        "release": (3.9, 0.17),
    }
    lines = [
        "digraph philosophers {",
        "splines=true;",
        'node [fontname="DejaVu Sans", fontsize=11];',
        "edge [arrowsize=0.6];",
    ]

    def position(name: str) -> str:
        """Return a pinned neato position for a node name like take3."""
        kind, number = name[:-1], int(name[-1]) - 1
        radius, shift = layout[kind]
        angle = math.pi / 2 - 2 * math.pi * (number + shift) / PHILOSOPHERS
        return f"{radius * math.cos(angle):.2f},{radius * math.sin(angle):.2f}!"

    for place, tokens in zip(net.places, initial):
        token_text = "●" if tokens else " "
        lines.append(
            f'"{place}" [shape=circle, width=0.45, fixedsize=true, '
            f'label="{token_text}", xlabel="{place}", pos="{position(place)}"];'
        )
    for transition in net.transitions:
        lines.append(
            f'"{transition.name}" [shape=box, style=filled, fillcolor=gray20, '
            f'width=0.3, height=0.08, label="", xlabel="{transition.name}", '
            f'pos="{position(transition.name)}"];'
        )
        for place in transition.inputs:
            lines.append(f'"{place}" -> "{transition.name}";')
        for place in transition.outputs:
            lines.append(f'"{transition.name}" -> "{place}";')
    lines.append("}")
    return "\n".join(lines)


def main() -> None:
    FIGURES_DIRECTORY.mkdir(parents=True, exist_ok=True)
    OUTPUT_DIRECTORY.mkdir(parents=True, exist_ok=True)
    net, initial = build_net()
    render_dot(
        net_to_circular_dot(net, initial),
        FIGURES_DIRECTORY / "philosophers_net.png",
        engine="neato",
    )

    markings, edges = net.reachability_graph(initial)
    eating_sets = [
        [
            number
            for number in range(1, PHILOSOPHERS + 1)
            if marking[net.index(f"eat{number}")] == 1
        ]
        for marking in markings
    ]

    lines = [
        "digraph reachability {",
        'node [shape=box, style=rounded, fontname="DejaVu Sans"];',
        'edge [dir=both, arrowsize=0.6, fontname="DejaVu Sans", fontsize=11];',
    ]
    for node, eating in enumerate(eating_sets):
        if eating:
            sector = sum(eating) / len(eating) - 1
            if len(eating) == 2 and eating[1] - eating[0] == 3:
                sector = eating[1] % PHILOSOPHERS
            radius = 2.6 * len(eating)
        else:
            sector, radius = 0.0, 0.0
        angle = math.pi / 2 - 2 * math.pi * sector / PHILOSOPHERS
        label = ", ".join(map(str, eating)) or "∅"
        lines.append(
            f'm{node} [label="μ{node}\\n{{{label}}}", '
            f'pos="{radius * math.cos(angle):.2f},{radius * math.sin(angle):.2f}!"];'
        )

    for source, name, target in edges:
        if name.startswith("take"):
            lines.append(f'm{source} -> m{target} [label="{name[-1]}"];')
    lines.append("}")
    render_dot(
        "\n".join(lines),
        FIGURES_DIRECTORY / "philosophers_reachability.png",
        engine="neato",
    )

    invariant_violations = 0
    neighbours_eating = 0
    for marking in markings:
        for number in range(1, PHILOSOPHERS + 1):
            previous = (number - 2) % PHILOSOPHERS + 1
            think = marking[net.index(f"think{number}")]
            eat = marking[net.index(f"eat{number}")]
            fork = marking[net.index(f"fork{number}")]
            previous_eat = marking[net.index(f"eat{previous}")]
            if think + eat != 1 or fork + eat + previous_eat != 1:
                invariant_violations += 1
            if eat and previous_eat:
                neighbours_eating += 1
    dead_markings = [
        marking
        for marking in markings
        if not any(
            net.is_enabled(marking, transition) for transition in net.transitions
        )
    ]
    fired = {name for _, name, _ in edges}

    lines = ["reachable markings (eating philosophers)"]
    lines += [
        f"\tM{node}\t{{{', '.join(map(str, eating)) or '-'}}}"
        for node, eating in enumerate(eating_sets)
    ]
    lines += [
        f"markings\t{len(markings)}",
        f"edges\t{len(edges)}",
        f"max eating at once\t{max(len(eating) for eating in eating_sets)}",
        f"neighbours eating together\t{neighbours_eating}",
        f"invariant violations\t{invariant_violations}",
        f"dead markings\t{len(dead_markings)}",
        f"transitions that fire\t{len(fired)} of {len(net.transitions)}",
    ]
    report = "\n".join(lines)
    (OUTPUT_DIRECTORY / "philosophers.txt").write_text(f"{report}\n", encoding="utf-8")
    print(report)


if __name__ == "__main__":
    main()
