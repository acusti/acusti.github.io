---
layout: post
title: 'oxc-transform-react 0.156.0: Counting On Depending On'
baseline: Learn how to find and fix components with mismatched useMemo or useCallback dependency lists
category: blog
published: false
tags: [react, react-compiler, oxc, vite, memoization, javascript, typescript]
---

If you still have manual `useMemo` and `useCallback` calls in your codebase, you should pay attention to `oxc-transform-react` [0.156.0][release]. It stops compiling components with mismatched dependency lists, and by default it won’t tell you. It also fixes a handful of bugs where compiled components rendered the wrong thing.

## What’s Now Skipped

A component or hook is left uncompiled if any of its `useMemo` or `useCallback` dependency lists is missing a dependency or has an extra one ([#28101][]). Here’s one of each:

```tsx
export function SortedList({ items, sortKey }: Props) {
    const sorted = useMemo(
        () => sortBy(items, sortKey ?? 'name'),
        // missing: sortKey
        [items],
    );
    // ...
}

export function Row({ id, label, onSelect }: Props) {
    const handleClick = useCallback(
        () => onSelect(id),
        // extra: label
        [onSelect, id, label],
    );
    // ...
}
```

From 0.144.0 through 0.155.0, the compiler ignored the list in cases like these and used the dependencies that it inferred. That’s what the stable Babel plugin (1.0.0) does too. The trouble is that it changes when the value updates: uncompiled, `SortedList` only sorts again when `items` changes, and compiled, it also sorts again when `sortKey` changes. That’s probably what you wanted, but it isn’t what you wrote, and the compiler can’t know which one you meant. So it now leaves the whole function alone and your memoization works exactly as written. This matches React Compiler’s main branch.

The skip is silent by default ([a familiar theme][silent failures]). To see which components are affected, turn on `reportDiagnostics` and they’ll show up as build warnings:

```ts
reactCompiler({ compiler: { reportDiagnostics: true } });
```

```
react-compiler(MemoDependencies): Found extra memoization dependencies
   ,-[/src/Row.tsx:7:24]
 6 |         // extra: label
 7 |         [onSelect, id, label],
   :                        ^^|^^
   :                          `-- Unnecessary dependency `label`
 8 |     );
   `----
```

If you set `panicThreshold` to `'critical_errors'` or `'all_errors'`, you won’t need to go looking, because it will fail your build.

## How to Fix It

**Delete the `useMemo` or `useCallback`.** This is my preference. The compiler memoizes the value for you, with the right dependencies, and there’s no list left to get wrong:

```tsx
const sorted = sortBy(items, sortKey ?? 'name');
```

**Or correct the list.** Add what’s missing and remove what’s extra. If you use the `react-hooks/exhaustive-deps` lint rule, it’s probably already flagging these:

```tsx
const sorted = useMemo(
    () => sortBy(items, sortKey ?? 'name'),
    // both of the values that the callback reads
    [items, sortKey],
);
```

**Or leave it as is.** If the mismatch is deliberate, the component now behaves the way you wrote it, just without the compiler’s help. If you’re using `panicThreshold`, add a `'use no memo'` directive to the top of the function so that it doesn’t break the build.

There’s also an option to go back to the old behavior everywhere, which could be handy if you have a lot of these to work through:

```ts
reactCompiler({
    compiler: {
        environment: { validateExhaustiveMemoizationDependencies: false },
    },
});
```

I checked every file in [Outlyne](https://outlyne.com) (1,914 of them) and none of our components were affected.

## Stale Values From `try`/`catch`

In 0.155.0, this component compiles without a problem and its first render is right, but then it stops updating:

```tsx
export function LinkStatus({ href }: { href: string }) {
    let isValid = true;
    try {
        new URL(href);
    } catch {
        isValid = false;
    }
    return <span>{isValid ? 'Valid link' : 'Invalid link'}</span>;
}
```

Render that with a valid `href`, then change it to an invalid one, and it keeps saying “Valid link”. The compiler can see that `isValid` is only ever assigned `true` or `false`, but misses that `href` decides which one, so it treats the element as a constant and caches it once per mount. The same thing happens with an `if` inside of a `try` that picks between two constants.

Both are fixed in 0.156.0 ([#28005][], [#27817][]). The Babel plugin still has both bugs as of 1.0.0.

## A `catch` Crash Caught and Fixed

Say you’re debugging something and you comment out the one risky line in a `try` block:

```tsx
try {
    const options = { strict: true };
    // parse(json, options);
} catch {
    isValid = false;
}
```

Nothing left in there can throw, so the `catch` can never run. The compiler didn’t have an answer for that and panicked, and a panic in a native binding takes the whole Node process down with it, dev server included. If your `catch` had an `if`/`else` in it, there was no crash, but the component compiled to a function that renders nothing.

Both now compile like you’d expect ([#28066][]).

## Optional Chains

- `users?.find((user) => user.id === userId)!.name` lost its `?.` when compiled, so it threw if `users` was undefined. It’s now kept ([#28144][]).
- `page?.sections.map(…)` is now cached against that same chain ([#28165][]). This is a fix that could surface as a new error: if `page` goes from undefined to an object with no `sections`, the uncompiled code throws, but the compiled code used to hide it by reusing the value from the earlier render. Now it throws too.

And one last thing: if you’ve turned on the opt-in `enableJsxOutlining`, JSX with hyphenated props like `aria-label` no longer compiles to a syntax error ([#28111][]).

## Should You Upgrade?

Yes, but turn on `reportDiagnostics` when you do and see if anything new shows up. It’s in version 0.11.0 ([changelog][]) of [`@acusti/vite-plugin-react-compiler`][plugin].

[release]: https://github.com/oxc-project/oxc/releases/tag/crates_v0.156.0

[silent failures]: {% link _posts/2025-12-16-react-compiler-silent-failures-and-how-to-fix-them.md %}
[#28101]: https://github.com/oxc-project/oxc/pull/28101
[#28005]: https://github.com/oxc-project/oxc/pull/28005
[#27817]: https://github.com/oxc-project/oxc/pull/27817
[#28066]: https://github.com/oxc-project/oxc/pull/28066
[#28144]: https://github.com/oxc-project/oxc/pull/28144
[#28165]: https://github.com/oxc-project/oxc/pull/28165
[#28111]: https://github.com/oxc-project/oxc/pull/28111
[plugin]: https://uikit.acusti.ca/packages/vite-plugin-react-compiler/
[changelog]: https://github.com/acusti/uikit/blob/main/packages/vite-plugin-react-compiler/CHANGELOG.md#0110
