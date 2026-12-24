---
layout: post
title: 'oxc-transform-react 0.154.0: Tree-Shaking Annotations Fix'
baseline: oxc fixes its handling of no-side-effects annotations
category: blog
published: true
tags: [react, react-compiler, oxc, vite, javascript, typescript]
---

I maintain [`@acusti/vite-plugin-react-compiler`][plugin], a Vite plugin that applies React Compiler to your codebase via [oxc][]’s Rust port (not the original Babel version). It does so by using `oxc-transform-react`, which receives frequent updates and is still pre-1.0. So my plugin pins the exact version, and I go through what changed upstream before releasing each upgrade.

[0.154.0][release] is a small update with two fixes that affect what comes out of `transform()`, neither in the compiler itself.

## `@__NO_SIDE_EFFECTS__` After `export`

A `@__NO_SIDE_EFFECTS__` comment on a function tells your bundler that it can drop any call to that function whose result isn’t used. There are two natural places to put it:

```ts
/* @__NO_SIDE_EFFECTS__ */ export function useCount() {}

export /* @__NO_SIDE_EFFECTS__ */ function useCount() {}
```

0.153.0 kept the first and dropped the second, including on the components and hooks that it compiled. Nothing breaks when that happens, you just ship code that you thought was being tree-shaken. And it isn’t an exotic way to write it: zod’s `$constructor` [puts the annotation after `export`][zod].

As of 0.154.0, both survive ([#27504][]). When I built an app with Vite that calls two functions annotated this way without using the results, both calls were still in the bundle with 0.153.0, and both were gone with 0.154.0.

## Enum Members With a Unary Operator on a String

This one is more esoteric. Take this enum:

```ts
export enum E {
    A = -'1',
    B = ~'3',
    C = +'1',
}
```

TypeScript leaves those expressions for the runtime to evaluate, so you get `-1`, `-4` and `1`. oxc was evaluating them at build time and getting all three wrong: `NaN`, `-1` and the string `"1"`. Now it emits the expressions as written, the same as TypeScript ([#27447][]).

I looked for real code that does this and couldn’t find any. Of the 9,532 TypeScript source files in my repo’s dependencies, 611 declare an enum, and not one of them initializes a member like that.

## Should You Upgrade?

Yes, there’s nothing to look out for. Every JS and TS file in [my repo][uikit] compiles to identical code, diagnostics and source maps on both versions.

It’s in version 0.9.0 ([changelog][]) of `@acusti/vite-plugin-react-compiler`.

[plugin]: https://uikit.acusti.ca/packages/vite-plugin-react-compiler/
[oxc]: https://oxc.rs
[release]: https://github.com/oxc-project/oxc/releases/tag/crates_v0.154.0
[zod]: https://github.com/colinhacks/zod/blob/main/packages/zod/src/v4/core/core.ts
[#27504]: https://github.com/oxc-project/oxc/pull/27504
[#27447]: https://github.com/oxc-project/oxc/pull/27447
[uikit]: https://github.com/acusti/uikit
[changelog]: https://github.com/acusti/uikit/blob/main/packages/vite-plugin-react-compiler/CHANGELOG.md#090
