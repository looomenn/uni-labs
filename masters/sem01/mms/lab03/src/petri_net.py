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
