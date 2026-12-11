"""Lab 3, analysis task: reachable markings of Petri net variant 1."""

from pathlib import Path

import numpy as np

from petri_net import (
    PetriNet,
    Transition,
    format_marking,
    graph_to_dot,
    net_to_dot,
    render_dot,
)

ROOT_DIRECTORY = Path(__file__).resolve().parent.parent
FIGURES_DIRECTORY = ROOT_DIRECTORY / "fig"
OUTPUT_DIRECTORY = ROOT_DIRECTORY / "out"

INITIAL_MARKING = (1, 0, 0)
TOKEN_LIMIT = 3
NET = PetriNet(
    places=["p1", "p2", "p3"],
    transitions=[
        Transition("t1", inputs={"p3": 1}, outputs={"p1": 1}),
        Transition("t2", inputs={"p1": 1}, outputs={"p1": 1, "p2": 1}),
        Transition("t3", inputs={"p1": 1, "p2": 1}, outputs={"p2": 1, "p3": 1}),
        Transition("t4", inputs={"p2": 1, "p3": 1}, outputs={"p3": 1}),
    ],
)


def main() -> None:
    FIGURES_DIRECTORY.mkdir(parents=True, exist_ok=True)
    OUTPUT_DIRECTORY.mkdir(parents=True, exist_ok=True)

    render_dot(
        net_to_dot(NET, INITIAL_MARKING),
        FIGURES_DIRECTORY / "variant_net.png",
    )

    markings, edges = NET.reachability_graph(INITIAL_MARKING, token_limit=TOKEN_LIMIT)
    frontier = {
        node for node, marking in enumerate(markings) if max(marking) > TOKEN_LIMIT
    }
    render_dot(
        graph_to_dot(
            [
                f"μ{node}\\n{format_marking(marking)}"
                for node, marking in enumerate(markings)
            ],
            edges,
            highlighted=frontier,
            rank_direction="LR",
        ),
        FIGURES_DIRECTORY / "variant_reachability.png",
    )

    covering_markings, covering_edges = NET.coverability_graph(INITIAL_MARKING)
    render_dot(
        graph_to_dot(
            [
                f"μ{node}\\n{format_marking(marking)}"
                for node, marking in enumerate(covering_markings)
            ],
            covering_edges,
            rank_direction="LR",
        ),
        FIGURES_DIRECTORY / "variant_coverability.png",
    )

    incidence = NET.incidence_matrix()
    place_invariant = np.array([1, 0, 1])
    expanded = [
        marking for node, marking in enumerate(markings) if node not in frontier
    ]
    dead_markings = [
        marking
        for marking in expanded
        if not any(
            NET.is_enabled(marking, transition) for transition in NET.transitions
        )
    ]

    lines = ["reachable markings (p2 <= 3 expanded)"]
    lines += [
        f"\tM{node}\t{format_marking(marking)}" for node, marking in enumerate(markings)
    ]
    lines.append("reachability edges")
    lines += [f"\tM{source} -{name}-> M{target}" for source, name, target in edges]
    lines.append("coverability graph")
    lines += [
        f"\tM{source} {format_marking(covering_markings[source])} -{name}-> "
        f"M{target} {format_marking(covering_markings[target])}"
        for source, name, target in covering_edges
    ]
    lines.append("incidence matrix C (rows p1..p3, columns t1..t4)")
    lines += ["\t" + "\t".join(f"{value:+d}" for value in row) for row in incidence]
    lines.append(
        f"p-invariant y=(1,0,1): y*C = {(place_invariant @ incidence).tolist()}"
    )
    lines.append(f"dead markings among expanded\t{len(dead_markings)}")

    report = "\n".join(lines)
    (OUTPUT_DIRECTORY / "variant_analysis.txt").write_text(
        f"{report}\n", encoding="utf-8"
    )
    print(report)


if __name__ == "__main__":
    main()
