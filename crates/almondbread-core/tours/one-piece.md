---
id: one-piece
title: One piece, everywhere?
summary: The set is one piece. But are close points always joined by a short way? The answer is hidden in copies inside copies, and in a proof from December 2026.
place: dendrite-i
thumbnail: third-limb-island
---

## All one piece
center: -0.6, 0
span: 2.6
look: aurora
interior: period
iterations: auto
orbit: off
map: on
marker: off
labels: 0.05, 0.35, the heart; -1, 0.15, a bulb; -1.7548776662466927, 0, a minibrot

The big shape in the middle is the **heart**. Round **bulbs** sit on its edge, and smaller bulbs sit on them. Far out on the left is a **minibrot**, a small copy of the whole set.

The minibrot looks detached from the rest. It is not: a very thin line joins them. There are endlessly many minibrots, and not one of them is detached. In the 1980s, Adrien Douady and John Hubbard proved that the whole set is **one piece**.

## A harder question
center: 0, 0.99
span: 0.13
look: ice
interior: flat
circle: 0, 1, 0.05, the circle
labels: 0, 1, c = i

The whole set is one piece: that is certain. The harder question is about **small parts** of it. In a shape that is one piece, two points can be very close together and still be joined only by a long way round.

Here is a circle around the point c = i. Are the points of the set very close to c = i joined to it by a short way, one that stays **inside the circle**? And is this true around every point, for every circle, however small?

This is the question of this tour. Mathematicians call it **MLC**: "the Mandelbrot set is locally connected".

## What could go wrong
center: -0.1011, 0.9563
span: 0.12
labels: -0.10109636384562, 0.95628651080914, a fork

Think of a comb with endlessly many teeth, closer and closer together. It is one piece, because its back joins the teeth. Now take the tips of two teeth that are side by side. They are very close, but the way from one to the other is long: down one tooth, along the back, and up the next.

The set also has endlessly many branches close together, for example around this fork. Here they get shorter and shorter, so the ways between them get short, too. But if there were a place where they all stay long, like the teeth of the comb, close points there would have **no short way**. Then MLC would be false.

## Where the question is open
center: -0.6, 0
span: 2.6
labels: -1.7548776662466927, 0, a minibrot

Is there such a place? Around 1990, Jean-Christophe Yoccoz proved that there is **always a short way**, around all points except one kind: the points in a copy of the set, inside a smaller copy, inside a still smaller copy, and so on **without end**.

For many of these points the question stayed open. In December 2026, Manvir Jaswal published **a new proof** for them, too.

In this tour we explore how it works, and at the end, how well it has been checked. First we follow one such chain of copies, and start with the labelled minibrot.

## The first copy
center: -1.762, 0
span: 0.1
labels: -1.7548776662466927, 0, period 3

This is the minibrot from the last card. For every c in its heart, z ends up moving round 3 places, again and again. So we call it the **period-3** minibrot.

It is a copy of the whole set, so it has its own minibrots. Their periods are larger, and so we can tell the copies apart.

## A copy in the copy
center: -1.7588096083147582, 0.018995022273523298
span: 0.0009
labels: -1.7588096083147582, 0.018995022273523298, period 12

One of them is this minibrot, with period 12. It is part of the period-3 copy, and its heart is about 120 times smaller.

It has its own minibrots again.

## Back to the question
center: -1.7587130430933822, 0.019051173569500278
span: 0.0000042
circle: -1.7587130430933822, 0.019051173569500278, 0.00000142, the circle
labels: -1.7587130430933822, 0.019051173569500278, period 60

This is the third copy, with period 60, and the chain goes on without end. Some point c lies in **all** its copies. Are the points close to c joined to it by a short way?

Every copy is **one piece**. So when a whole copy fits into a circle around c, as the period-60 copy fits into this circle, it joins the points close to c inside the circle. For a smaller circle, we take a smaller copy from the chain.

So the question is now: is there always a copy that is small enough? Or is there a size below which the copies of a chain never go?

## How small do they get?
center: -1.762, 0
span: 0.1
circle: -1.7548776662466927, 0, 0.03545, the whole copy
labels: -1.7548776662466927, 0, its heart

The **hearts** of the copies get smaller than any size you can name. But a copy also has branches. Here, the circle around the whole period-3 copy is about 4 times as wide as its heart.

Could the branches of later copies be a million times as long as their hearts? Then the copies might stay large, although their hearts are tiny. The new proof says no: **one limit** holds for all copies that sit on a branch, like this one. So these copies get as small as we like, together with their hearts.

## Why is there a limit?
center: -0.3, 0
span: 2.8
orbit: on
orbit-length: 30
julia: on
probe: -1.7548776662466927, 0

How does the new proof show this? Here is its main idea. The marker is in the heart of the period-3 copy. The 3 white dots show where z goes, again and again: left, middle, right. The panel at the bottom shows the **Julia set** of this c, all starting numbers for which z stays small. It has a small black part at each of these 3 places; the left one is tiny.

The proof looks at the free space around these parts. If they had almost none, the whole Julia set could not have much either. But around the whole one there is always plenty. So the small parts have enough space, too, and this keeps the branches of the copy short.

## Is it proven now?
center: -1.38, 0
span: 0.32
orbit: off
julia: off
labels: -1.3107026413368328, 0, period 4; -1.3815474844320617, 0, period 8; -1.3969453597045605, 0, 16

The new proof has a second part, for chains of **bulbs**, each one on the bulb before, like these. Dzmitry Dudko and Mikhail Lyubich had already published a proof for many of these cases.

Together the two parts have about 300 pages, and AI models were used throughout the work. Who can check all that? On 25 December 2026, Kaarel Kurik published a second version, built on Jaswal's papers and written by AI agents for **Lean**. Lean is a computer program that checks every single step of a proof. It accepted the whole proof: there is **always** a short way, around every point.

So **MLC is proven, and checked by a computer**. But on 29 December 2026 we knew of no expert who had reviewed all of it. Here are [Jaswal's paper](https://zenodo.org/records/25542974) and [the proof in Lean](https://github.com/KaarelKurik/mandelbrot-mlc).

## Your turn
center: -1.762, 0
span: 0.1
interior: period
orbit: on
probe: pointer

::: mac
Look for smaller and smaller copies yourself: press **N** to fly to the next minibrot, again and again.
:::
::: touch
Look for smaller and smaller copies yourself: zoom in on a thin branch until you see a new minibrot, and then do the same there.
:::

Often these copies are neighbours, not one inside the other as in a chain. Even in a chain, you only ever see the first few copies. What happens at its end, only a proof can tell.

**Finish** ends the tour and you stay here. **End tour** takes you back to the view you had before the tour. Both bring back your own settings.
