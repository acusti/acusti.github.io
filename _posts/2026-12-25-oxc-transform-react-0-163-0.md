---
layout: post
title: 'oxc-transform-react 0.163.0: ESLint Comments No Longer Opt Out'
baseline: How to keep a component uncompiled on purpose, plus how to find and fix the ones that are now skipped by accident
category: blog
published: false
tags: [react, react-compiler, oxc, vite, eslint, javascript, typescript]
---

The [0.163.0][release] release of `oxc-transform-react` changes which components get compiled. Components with a react-hooks `eslint-disable` comment and ones that use `??=` are now compiled, and there’s one new case that gets skipped. It also fixes compiled components that crashed or showed the wrong thing.

I’m comparing it to 0.158.0, the last version that I upgraded to. (0.159.0 through 0.161.0 were never published to npm.)

## `eslint-disable` Comments

Until now, the compiler left a component or hook alone if it had a comment that disables one of the react-hooks lint rules, like this one:

```tsx
export function PageView({ page, track }: Props) {
    useEffect(() => {
        track(page);
        // eslint-disable-next-line react-hooks/exhaustive-deps
    }, []);

    return <h1>{page}</h1>;
}
```

`PageView` is now compiled ([#29655][]), and the effect still only runs once. The compiler checks your hooks and your `useMemo` and `useCallback` dependencies itself, so it doesn’t need to treat the comment as a warning sign. The Babel plugin still skips it (as of 1.0.0).

If you were relying on one of these comments to keep a component from being compiled, use the directive that’s meant for it:

```tsx
export function PageView({ page, track }: Props) {
    'use no memo';
    // ...
}
```

There are two exceptions:

- If the comment is there to hide a mismatched `useMemo` or `useCallback` dependency list, the component is still skipped, but because of the list ([as of 0.156.0][dependency lists]).
- If you’ve turned off `validateHooksUsage` or `validateExhaustiveMemoizationDependencies`, the comments work like they used to.

## What’s Now Skipped

A component or hook is left uncompiled if a function inside of it reassigns one of its own parameters, and another function nested inside of that one uses the parameter ([#29363][]). For example:

```tsx
export function TagInput({ draft }: Props) {
    const [tags, setTags] = useState<string[]>([]);
    const addTag = (name: string) => {
        name = name.trim();
        setTags((tags) => [...tags, name]);
    };
    // ...
}
```

`addTag` reassigns `name`, and the callback passed to `setTags` reads it. If nothing nested reads the parameter, as in `name = name.trim(); onAdd(name);`, the component still compiles. Both 0.158.0 and the Babel plugin compile `TagInput`, so I filed an issue about it ([#32251][]).

This skip doesn’t come with a diagnostic, so `oxc-transform-react` won’t report it, even with `reportDiagnostics` on, and `panicThreshold` won’t fail your build. I updated my plugin to warn about it when `reportDiagnostics` is on:

```ts
reactCompiler({ compiler: { reportDiagnostics: true } });
```

```
React Compiler skipped this function: Nested mutable parameter capture

   ,-[/src/TagInput.tsx:5:8]
 5 | export function TagInput({ draft }: Props) {
   :        ^
   `----
```

The plugin now also warns about the other skips that don’t have a diagnostic, like a component with a `using` declaration. If you use `oxc-transform-react` directly, turn on `reportCompilationOutcomes` and look for outcomes where `kind` is `'skipped'`.

### How to Fix It

**Copy the parameter into a `const`** and use that instead:

```tsx
const addTag = (name: string) => {
    const trimmed = name.trim();
    setTags((tags) => [...tags, trimmed]);
};
```

**Or leave it uncompiled.** It still works, it just isn’t memoized.

No component or hook in my repo, its dependencies or [Outlyne](https://outlyne.com) was affected.

## Crashes and Stale Values

This component throws when it’s compiled with 0.158.0:

```tsx
export function LastSeen({ user }: Props) {
    const format = () => `Last seen ${user!.lastSeen}`;
    return <p>{user ? format() : 'Never signed in'}</p>;
}
```

`format` is only called if there’s a `user`, but the compiled version reads `user.lastSeen` on every render to check if it can reuse `format`. When `user` is `null`, that’s a `TypeError`. As of 0.162.0, it checks `user` instead ([#29363][]). The Babel plugin has the same bug.

Two more:

- A `useMemo` that returns an object with a new `Map` followed by a computed string, like ``{ fields: new Map(), key: `draft-${id}` }``, threw a `ReferenceError` on every render ([#29376][]). The Babel plugin doesn’t throw, but it keeps using the old `Map` when `id` changes.
- A value that can be either a number or an array, where the code does math on the number and pushes to the array, kept the items from the previous render ([#29363][]). The Babel plugin does too.

## Now Compiled

These were all skipped in 0.158.0:

- `??=`, `||=` and `&&=`, including `ref.current ??= new Set()` in an event handler ([#29137][])
- `id ?? nextId.current++`, or any other `++` on a ref inside of a `??` or a ternary ([#31039][])
- a component that takes `props` without destructuring it and passes a ref from it, as in `ref={props.inputRef}` ([#29754][])
- a `try` that has a constant and a `??` in it, followed by an empty `catch` ([#29018][])
- a hook callback that calls a function declared further down in the component ([#29641][])

The Babel plugin skips all of these except for the `++`, which it compiles to the wrong value (the new one instead of the old one).

If you use `panicThreshold`, the first one could fail your build. The compiler used to stop at the `??=`, and now it can get far enough to find a real problem in the same component.

## Should You Upgrade?

Yes. Turn on `reportDiagnostics` to check for the new skip, and add `'use no memo'` to any component that needs to stay uncompiled.

It’s in version 0.13.0 ([changelog][]) of [`@acusti/vite-plugin-react-compiler`][plugin].

[release]: https://github.com/oxc-project/oxc/releases/tag/crates_v0.163.0

[dependency lists]: {% link _posts/2026-10-29-oxc-transform-react-0-156-0.md %}
[#29655]: https://github.com/oxc-project/oxc/pull/29655
[#29363]: https://github.com/oxc-project/oxc/pull/29363
[#32251]: https://github.com/oxc-project/oxc/issues/32251
[#29376]: https://github.com/oxc-project/oxc/pull/29376
[#29137]: https://github.com/oxc-project/oxc/pull/29137
[#31039]: https://github.com/oxc-project/oxc/pull/31039
[#29754]: https://github.com/oxc-project/oxc/pull/29754
[#29018]: https://github.com/oxc-project/oxc/pull/29018
[#29641]: https://github.com/oxc-project/oxc/pull/29641
[plugin]: https://uikit.acusti.ca/packages/vite-plugin-react-compiler/
[changelog]: https://github.com/acusti/uikit/blob/main/packages/vite-plugin-react-compiler/CHANGELOG.md#0130
