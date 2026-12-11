#show figure.where(kind: "listing"): set figure(supplement: [Лістинг])
#show figure.where(kind: "listing-continued"): set figure.caption(position: top)

#heading(numbering: none, level: 1)[Додаток А. Програмний код моделі мережі Петрі]

#counter(figure.where(kind: "listing")).update(0)
#show figure.where(kind: "listing"): set figure(numbering: (n) => [А.#n])

#figure(
  caption: [Клас мережі Петрі],
  kind: "listing",
```python
"""Place/transition Petri net with reachability and coverability graphs."""

import math
import subprocess
from collections import deque
from dataclasses import dataclass
from pathlib import Path

import numpy as np

OMEGA = math.inf
Marking = tuple[float, ...]


@dataclass
class Transition:
    name: str
    inputs: dict[str, int]
    outputs: dict[str, int]


@dataclass
class PetriNet:
    places: list[str]
    transitions: list[Transition]

    def index(self, place: str) -> int:
        """Return the position of a place in a marking vector."""
        return self.places.index(place)
```
) <lst-petri-net>

#figure(
  caption: [Продовження лістингу #ref(<lst-petri-net>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
    def is_enabled(self, marking: Marking, transition: Transition) -> bool:
        """Check that every input place holds at least the arc weight."""
        return all(
            marking[self.index(place)] >= weight
            for place, weight in transition.inputs.items()
        )

    def fire(self, marking: Marking, transition: Transition) -> Marking:
        """Return the marking after firing an enabled transition."""
        result = list(marking)
        for place, weight in transition.inputs.items():
            result[self.index(place)] -= weight
        for place, weight in transition.outputs.items():
            result[self.index(place)] += weight
        return tuple(result)

    def incidence_matrix(self) -> np.ndarray:
        """Build C[place, transition] = outputs - inputs."""
        matrix = np.zeros((len(self.places), len(self.transitions)), dtype=int)
        for column, transition in enumerate(self.transitions):
            for place, weight in transition.inputs.items():
                matrix[self.index(place), column] -= weight
            for place, weight in transition.outputs.items():
                matrix[self.index(place), column] += weight
        return matrix
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-petri-net>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
    def reachability_graph(
        self,
        initial: Marking,
        token_limit: int = 1000,
    ) -> tuple[list[Marking], list[tuple[int, str, int]]]:
        """Breadth-first search that does not expand markings above token_limit."""
        markings = [initial]
        edges = []
        queue = deque([0])
        while queue:
            source = queue.popleft()
            if max(markings[source]) > token_limit:
                continue
            for transition in self.transitions:
                if not self.is_enabled(markings[source], transition):
                    continue
                target_marking = self.fire(markings[source], transition)
                if target_marking not in markings:
                    markings.append(target_marking)
                    queue.append(len(markings) - 1)
                edges.append((source, transition.name, markings.index(target_marking)))
        return markings, edges
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-petri-net>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
    def coverability_graph(
        self,
        initial: Marking,
    ) -> tuple[list[Marking], list[tuple[int, str, int]]]:
        """Karp-Miller construction with merging of equal markings."""
        markings = [initial]
        ancestors = {0: [initial]}
        edges = []
        queue = deque([0])

        while queue:
            source = queue.popleft()
            for transition in self.transitions:
                if not self.is_enabled(markings[source], transition):
                    continue
                target_marking = list(self.fire(markings[source], transition))
                for ancestor in ancestors[source]:
                    covers = all(
                        new >= old for new, old in zip(target_marking, ancestor)
                    )
                    if covers and tuple(target_marking) != ancestor:
                        for position, old in enumerate(ancestor):
                            if target_marking[position] > old:
                                target_marking[position] = OMEGA
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-petri-net>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
                target_marking = tuple(target_marking)
                if target_marking not in markings:
                    markings.append(target_marking)
                    target = len(markings) - 1
                    ancestors[target] = ancestors[source] + [target_marking]
                    queue.append(target)
                edges.append((source, transition.name, markings.index(target_marking)))
        return markings, edges


def format_marking(marking: Marking) -> str:
    """Render a marking as (1, ω, 0)."""
    values = ["ω" if value == OMEGA else str(int(value)) for value in marking]
    return f"({', '.join(values)})"


def render_dot(source: str, path: Path, engine: str = "dot") -> None:
    """Render Graphviz source to PNG with the given layout engine."""
    subprocess.run(
        [engine, "-Tpng", "-Gdpi=170", "-o", str(path)],
        input=source.encode("utf-8"),
        check=True,
    )
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-petri-net>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
def net_to_dot(net: PetriNet, initial: Marking, rank_direction: str = "LR") -> str:
    """Describe places as circles with tokens and transitions as bars."""
    lines = [
        "digraph net {",
        f"rankdir={rank_direction};",
        'node [fontname="DejaVu Sans"];',
        'edge [arrowsize=0.7, fontname="DejaVu Sans"];',
    ]
    for place, tokens in zip(net.places, initial):
        token_text = "●" * int(tokens) if tokens else " "
        lines.append(
            f'"{place}" [shape=circle, width=0.6, fixedsize=true, '
            f'label="{token_text}", xlabel="{place}"];'
        )
    for transition in net.transitions:
        lines.append(
            f'"{transition.name}" [shape=box, style=filled, fillcolor=gray20, '
            f'width=0.12, height=0.5, label="", xlabel="{transition.name}"];'
        )
        for place, weight in transition.inputs.items():
            label = f' [label="{weight}"]' if weight > 1 else ""
            lines.append(f'"{place}" -> "{transition.name}"{label};')
        for place, weight in transition.outputs.items():
            label = f' [label="{weight}"]' if weight > 1 else ""
            lines.append(f'"{transition.name}" -> "{place}"{label};')
    lines.append("}")
    return "\n".join(lines)
```
)

#figure(
  caption: [Кінець лістингу #ref(<lst-petri-net>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
def graph_to_dot(
    labels: list[str],
    edges: list[tuple[int, str, int]],
    highlighted: set[int] | None = None,
    rank_direction: str = "TB",
) -> str:
    """Describe a marking graph, dashed nodes mark the cut-off frontier."""
    highlighted = highlighted or set()
    lines = [
        "digraph markings {",
        f"rankdir={rank_direction};",
        'node [shape=box, style=rounded, fontname="DejaVu Sans"];',
        'edge [fontname="DejaVu Sans", fontsize=11, arrowsize=0.7];',
    ]
    for node, label in enumerate(labels):
        style = ', style="rounded,dashed"' if node in highlighted else ""
        lines.append(f'm{node} [label="{label}"{style}];')
    for source, name, target in edges:
        lines.append(f'm{source} -> m{target} [label="{name}"];')
    lines.append("}")
    return "\n".join(lines)
```
)


#heading(numbering: none, level: 1)[Додаток Б. Програмний код аналізу мережі варіанта 1]

#counter(figure.where(kind: "listing")).update(0)
#show figure.where(kind: "listing"): set figure(numbering: (n) => [Б.#n])

#figure(
  caption: [Аналіз мережі варіанта 1],
  kind: "listing",
```python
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
```
) <lst-variant-analysis>

#figure(
  caption: [Продовження лістингу #ref(<lst-variant-analysis>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-variant-analysis>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Кінець лістингу #ref(<lst-variant-analysis>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)


#heading(numbering: none, level: 1)[Додаток В. Програмний код моделі обідаючих філософів]

#counter(figure.where(kind: "listing")).update(0)
#show figure.where(kind: "listing"): set figure(numbering: (n) => [В.#n])

#figure(
  caption: [Модель обідаючих філософів],
  kind: "listing",
```python
"""Lab 3, synthesis task 1: five dining philosophers taking both forks at once."""

import math
from pathlib import Path

from petri_net import PetriNet, Transition, render_dot

ROOT_DIRECTORY = Path(__file__).resolve().parent.parent
FIGURES_DIRECTORY = ROOT_DIRECTORY / "fig"
OUTPUT_DIRECTORY = ROOT_DIRECTORY / "out"

PHILOSOPHERS = 5
```
) <lst-dining-philosophers>

#figure(
  caption: [Продовження лістингу #ref(<lst-dining-philosophers>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-dining-philosophers>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-dining-philosophers>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-dining-philosophers>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-dining-philosophers>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Продовження лістингу #ref(<lst-dining-philosophers>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)

#figure(
  caption: [Кінець лістингу #ref(<lst-dining-philosophers>, supplement: none)],
  kind: "listing-continued",
  supplement: none,
  numbering: none,
```python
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
```
)
