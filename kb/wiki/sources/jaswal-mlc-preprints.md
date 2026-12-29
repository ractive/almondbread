---
title: "Jaswal: The Mandelbrot set is locally connected (preprints and a Lean proof)"
type: source
authors: ["Manvir Jaswal"]
year: 2026
raw: "web"
status: skimmed
tags: [mlc, local-connectivity, minibrot, renormalization, tour]
---

# Jaswal: The Mandelbrot set is locally connected (preprints and a Lean proof)

**URL:** <https://zenodo.org/records/25542974> (main paper, v4, 2026-12-22, 26 pages) · **Not saved**
(read 2026-12-23) · **Terms:** CC BY 4.0.

**Status on 2026-12-29: MLC is proven in Lean 4; no expert review of the papers or of the Lean text
is known.** (On 2026-12-23 it was only a claim.) Say "proven, and checked by a computer", with the
date and without claiming expert review; check the status again before each release.

## The Lean proof

<https://github.com/KaarelKurik/mandelbrot-mlc>, Kaarel Kurik, public since 2026-12-25; read
2026-12-29: the README and `lean/Challenge.lean`, not the proof, and we did not run it ourselves.

- The statement uses Mathlib only and has no hypotheses: the set of c for which the orbit of 0 under
  `z^2 + c` is bounded is a `LocallyConnectedSpace`. We read it: it is MLC.
- By its README: only the axioms `propext`, `Classical.choice` and `Quot.sound`; accepted by Lean's
  kernel, `comparator` and the independent checkers nanoda and con-ron; written by AI agents from
  Jaswal's papers, some results by another route; no human expert has reviewed it. MathWorld
  (updated 2026-12-28) lists it as a formal proof, checked by the Palomar Registry, and Jaswal's
  written proof as under review.
- For bounded type it has its own argument instead of Dudko and Lyubich's Theorem B. That matters:
  issue 3 of the audit (2026-12-27) reports an error in a lemma of Lyubich's 1997 paper on which
  Theorem B depends; Jaswal answered with other references for the next version.
- Density of hyperbolicity (`mandelbrot_interior_eq` in `lean/ChallengeArea.lean`, accepted by
  `comparator` on 2026-12-29): the interior of the set is the set of c with an attracting cycle.
- The bounds at primitive levels, with one constant for every period, are proved there too
  (`MLC.Ub.prim_beau`, `prim_geo`; not run through `comparator`).

## What it is

A main paper that assembles the proof from two older theorems and two new preprints. The author
states that AI models were used throughout the research, checking and writing.

- Primitive copies, v3, 69 pages: <https://zenodo.org/records/25506930>
- Satellite nests with unbounded denominators, v2, 165 pages: <https://zenodo.org/records/25506943>
- Nearly neutral cycles, v2, 32 pages (support for the satellite case):
  <https://zenodo.org/records/25506946>

## What it covers

Only the introductions and the main paper's proof of local connectivity were read; the proofs of the
new estimates were not checked.

- Four cases (main paper, sections 1 and 4): c in finitely many copies (Yoccoz, around 1990);
  infinitely many primitive levels (new); eventually satellite with bounded period ratios (Dudko and
  Lyubich, Publ. Math. IHES 2026); eventually satellite with unbounded ratios (new).
- Primitive copies, Theorem 1.1: a primitive copy lies within `C r` of its nucleus, `r` the conformal
  radius of its main component, with one constant C for every copy.
- How (outline in its section 1, read 2026-12-25): Theorem 1.4, a map whose renormalization is
  primitive of period p has width `W(F) >= c0 p W(RF) - p`, `W` the reciprocal modulus, c0 absolute.
  The polynomial itself has width 2 pi, so the small Julia sets have width at most
  `(1 + 2 pi / p) / c0` (a priori bounds, Theorem 1.3); Schwarz and Koebe turn that into the size of
  the copy. At satellite levels no absolute bound can hold, so that paper argues differently (a
  sharper Pommerenke-Levin-Yoccoz inequality, and rays of sibling satellites as barriers).
- Formula (1.1) there: `1/r = 2 |Λ|² |1 + Σ 1/(2z_1 ··· 2z_j)|`, `Λ = ∏ 2 z_j` over 0 < j < p. So
  `r` is half of our size estimate `1/(b l²)`
  ([Reference selection](../techniques/reference-selection.md)). If the theorem holds, that estimate
  is right for every primitive minibrot up to one fixed factor.
- Our check of the period-3 copy (2026-12-23, f64): 1/r = 105.07, and the far tip at -1.79033 is
  3.72 r from the nucleus. Both agree with the paper.

## Reliability

- AI-assisted audit by Elliot Glazer: <https://github.com/elliotglazer/mlc-audit>. It finds no
  unresolved gap after its own repairs, and says itself that it has no independent human endorsement
  and no formal proof certificate. It covers v3 of the main paper, not v4.
- Ricardo Pérez-Marco, who works in the field, on X on 2026-12-22, about a proof of MLC that the post
  does not name: "it looks good! Very good indeed!"
  (<https://x.com/rperezmarco/status/2135462418125906185>).

# Citations

- <https://zenodo.org/records/25542974>
- <https://zenodo.org/records/25506930>
- <https://zenodo.org/records/25506943>
- <https://zenodo.org/records/25506946>
- <https://github.com/elliotglazer/mlc-audit>
- <https://github.com/elliotglazer/mlc-audit/issues/3>
- <https://github.com/KaarelKurik/mandelbrot-mlc>
- <https://mathworld.wolfram.com/Douady-HubbardConjecture.html>
- <https://x.com/rperezmarco/status/2135462418125906185>
