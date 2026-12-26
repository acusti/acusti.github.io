---
layout: post
title: 'oxc-transform-react 0.155.0: Half an Emoji'
baseline: Upgrade without hesitation or sit it out, either is justifiable
category: blog
published: false
tags: [react, react-compiler, oxc, vite, javascript, unicode]
---

The [0.155.0][release] release of `oxc-transform-react` is largely irrelevant to React Compiler users. The one fix that affects them only applies to code with half of an emoji in it.

JavaScript strings are UTF-16, so an emoji like 😀 is stored as two code units: a high surrogate followed by a low surrogate. If you cut a string between them, you’re left with a lone surrogate, which renders as a � or nothing at all. So code that truncates text will often check for one at the cut:

```tsx
export function Truncated({ text, max }: Props) {
    const last = text.charAt(max - 1);
    const isSplit = last >= '\ud800' && last <= '\udbff';
    const end = isSplit ? max - 1 : max;
    return <span title={text}>{text.slice(0, end)}</span>;
}
```

`'\ud800'` and `'\udbff'` are the bounds of the high surrogate range, and they’re also lone surrogates themselves. Rust strings are UTF-8, which can’t represent those, and through 0.154.0 the compiled component came out like this:

```js
const isSplit = last >= '�d800' && last <= '�dbff';
```

That’s a replacement character followed by the literal text `d800`. No high surrogate sorts after it, so the check never passes and the component cuts the emoji in half, without an error or a warning.

0.155.0 moves string literals to a type that can hold any UTF-16 string ([#26548][]), and the compiled check matches the one you wrote.

This only affected functions that the compiler compiled. The same literal in a plain utility function was always printed correctly.

## Should You Upgrade?

Yes, there are no caveats, but there’s also no hurry unless you have a component like the one above. I compiled around 13,700 files from my repo’s dependencies with both versions, and the only differences were in six files from chai, loupe and core-js, every one of them this fix. (And even those only showed up with `compilationMode: 'all'`, which compiles every function, not just components and hooks.)

It’s in version 0.10.0 ([changelog][]) of [`@acusti/vite-plugin-react-compiler`][plugin].

[release]: https://github.com/oxc-project/oxc/releases/tag/crates_v0.155.0
[#26548]: https://github.com/oxc-project/oxc/pull/26548
[plugin]: https://uikit.acusti.ca/packages/vite-plugin-react-compiler/
[changelog]: https://github.com/acusti/uikit/blob/main/packages/vite-plugin-react-compiler/CHANGELOG.md#0100
