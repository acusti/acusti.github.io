---
layout: post
title: 'oxc-transform-react 0.158.0: Many Fixes Plus One New Skip'
baseline: Why I skipped 0.157.0, what 0.158.0 stops compiling and how to fix it, and fixes for stale renders
category: blog
published: false
tags: [react, react-compiler, oxc, vite, memoization, javascript, typescript]
---

This is a big `oxc-transform-react` update. Between 0.156.0 and [0.158.0][release], thirteen bugs that made compiled components render the wrong thing (or crash) were fixed, and the Babel plugin has twelve of them too. There’s also one new case where the compiler gives up on a component that it used to compile.

## What’s Now Skipped

A component or hook is left uncompiled when all of these are true:

- it passes a callback to a function call and keeps the result of that call
- the callback reassigns one of the component’s own variables
- the call is inside an `if`, a loop, a `switch`, a ternary or a `&&`

For example:

```tsx
export function EmailField({ value, touched }: Props) {
    let warning = '';
    let valid = true;
    if (touched) {
        valid = validate(value, (message) => {
            warning = message;
        });
    }
    return <p className={valid ? 'ok' : 'error'}>{warning}</p>;
}
```

The reason you get is “Cannot reassign variable after render completes”. As far as the compiler knows, whatever `validate` returns could be holding on to that callback, and calling it after the render is over would reassign `warning` too late for anyone to see it. The same code outside of an `if` was already being skipped. What’s new (as of 0.157.0) is that the check now sees inside of conditions and loops as well ([#26893][]).

If you ignore the return value, so just `validate(value, …)` on its own line, it still compiles. The Babel plugin compiles all of these cases, both in the stable release and in the latest experimental build that I tried.

To find out if you have any, turn on `reportDiagnostics` and look for that message in your build output:

```ts
reactCompiler({ compiler: { reportDiagnostics: true } });
```

If you have `panicThreshold` set to `'critical_errors'` or `'all_errors'`, it will fail your build instead.

### How to Fix It

**Move the call into its own function,** outside of the component. The variable being reassigned then belongs to that function and not to the component, so there’s nothing for the compiler to worry about:

```tsx
function checkEmail(value: string) {
    let warning = '';
    const valid = validate(value, (message) => {
        warning = message;
    });
    return { valid, warning };
}

export function EmailField({ value, touched }: Props) {
    const { valid, warning } = touched
        ? checkEmail(value)
        : { valid: true, warning: '' };
    return <p className={valid ? 'ok' : 'error'}>{warning}</p>;
}
```

I’d argue that’s better code anyway. The component goes back to being a description of what to render, and `checkEmail` is easy to test on its own.

**Or collect into an array** if you want the smallest possible diff. Pushing to an array isn’t a reassignment:

```tsx
const warnings: string[] = [];
let valid = true;
if (touched) {
    valid = validate(value, (message) => {
        warnings.push(message);
    });
}
return <p className={valid ? 'ok' : 'error'}>{warnings.at(-1)}</p>;
```

Both versions compile on 0.158.0 and render the same thing as the original.

**Or leave it uncompiled.** It still works, it just isn’t memoized. With `panicThreshold` on, add `'use no memo'` to the top of the component to keep your build passing.

## Why I Skipped 0.157.0

Most of the fixes below landed in 0.157.0, but its version of that same check was much stricter. It also skipped components where a callback reassigns a variable that belongs to _another callback_, like this effect:

```tsx
useEffect(() => {
    let socket: Socket | undefined;
    (async () => {
        socket = await connect(url);
    })();
    return () => socket?.close();
}, [url]);
```

That’s a completely normal way to write an effect. `socket` belongs to one run of the effect, so there’s no way for it to mess with a render. But 0.157.0 refused to compile the component, and with `panicThreshold` on, it failed the build. In [Outlyne](https://outlyne.com), it reported new problems in eight files.

0.158.0 only looks at variables declared directly in the component or hook ([#28820][]), and all eight of those files are back to normal. Regressions like this one are why [my plugin][plugin] pins the exact version.

## Stale Renders

This component looks harmless:

```tsx
export function CartQuantity({ quantity, stock }: Props) {
    const notes: string[] = [];
    if (quantity > stock) {
        notes.push(`Only ${stock} in stock`);
        quantity = stock;
    }
    return (
        <p>
            Qty {quantity} {notes.join(' ')}
        </p>
    );
}
```

With 3 in stock, ask for 5 and you get “Qty 3 Only 3 in stock”, which is correct. Now change the quantity to 3, and you still see “Only 3 in stock”. Here’s the relevant part of the compiled output from 0.156.0:

```js
if ($[0] !== quantity || $[1] !== stock) {
    notes = [];
    if (quantity > stock) {
        notes.push(`Only ${stock} in stock`);
        quantity = stock;
    }
    $[0] = quantity; // ← already clamped to 3
    // ...
```

The cache key gets saved after `quantity` has been reassigned, so it remembers 3 when the prop was 5. When the prop really is 3, that looks like a cache hit. As of 0.157.0, the key is a copy of `quantity` from before the block ([#27420][]).

More in the same vein, where the compiled component showed something out of date:

- A variable that’s reassigned in a loop went back to its initial value on the next render with the same props, like a “Go to first error” link that turned into `#` ([#27421][]).
- A value set in an `if (prop)` branch that also has an early `return` was cached once per mount, like a save status stuck on “Saving” ([#27418][]).
- An allocation in a `useMemo` result, like `useMemo(() => ({ page, seen: new Set() }), [page])`, was shared between results, so a new `page` got the old `Set` ([#27427][]).

## Crashes

These threw an error where the uncompiled code doesn’t:

- `onClick={() => onFollow(user!.id)}` on a button that’s disabled when `user` is null. The compiler read `user.id` during render to check its cache, so it threw even though nobody could click the button ([#27070][]).
- Similarly, a callback that reads `ref.current.offsetWidth` when the compiler can’t tell that the value is a ref, as in `const ref = boxRef ?? ownRef` ([#27423][]).
- Adjusting state when a prop changes, by comparing a `useMemo` value to the previous one during render. The compiler dropped the memoization, so the value was new every time: “Too many re-renders” ([#27426][]).
- A hook written inline in an object, like `{ label, ref: useRef(null) }`. It was only called when the object needed to be rebuilt, so the number of hooks could change from one render to the next ([#27422][]).
- A component defined inside of a factory function, like `createList(getKey, renderItem)`, with a callback that uses the factory’s arguments. The callback was moved out to the top of the module, where those arguments don’t exist ([#26519][]).
- BigInt literals. Every one of them was printed as `undefined` ([#26161][]). This is the one bug of the thirteen that the Babel plugin doesn’t have, because it skips any function with a BigInt literal in it.

## Wrong Answers

- `const id = nextId.current++` gave you the new value and not the old one, so ids started at 1 ([#27424][]).
- `heights[i++ % columns] += height` evaluated `i++` twice, which put the heights in the wrong columns ([#27425][]).
- `{ ['__proto__']: value }` set the object’s prototype instead of creating a property ([#27428][]).

## Now Compiled

These used to be skipped:

- `count++` in a component when a closure also reads `count`, like a loop that counts the selected items for an `onClick` ([#26893][]). The Babel plugin still skips it.
- Handlers called from a `.map(…)` callback that change a global, like `window.location.hash = id` ([#27309][]). The Babel plugin skips this too.
- A debounced callback with a `cancel` method that reads the same ref ([#26181][]).

## A Few Leftovers

- One gap in the `useMemo` fix above: if the allocation has a type assertion, it’s still shared. `seen: [] as string[]` has the bug, while `seen: new Array<string>()` or a `const seen: string[] = []` inside of the callback doesn’t.
- Naming a ref with a non-ASCII first letter, like `élanRef`, crashed the whole process. Fixed in 0.158.0 ([#28758][]).
- Two fixes for code that took forever to compile: a loop around a `try` whose branches copy variables into each other could take seconds and gigabytes of memory ([#27417][]), and very long member chains (`a.b.c.d…`) could crash the process ([#27995][]). Chains with more than 500 links are now skipped.

## Should You Upgrade?

Yes, and go straight to 0.158.0. Turn on `reportDiagnostics` to check for the new skip.

It’s in version 0.12.0 ([changelog][]) of [`@acusti/vite-plugin-react-compiler`][plugin].

[release]: https://github.com/oxc-project/oxc/releases/tag/crates_v0.158.0
[#26893]: https://github.com/oxc-project/oxc/pull/26893
[#28820]: https://github.com/oxc-project/oxc/pull/28820
[#27420]: https://github.com/oxc-project/oxc/issues/27420
[#27421]: https://github.com/oxc-project/oxc/issues/27421
[#27418]: https://github.com/oxc-project/oxc/issues/27418
[#27427]: https://github.com/oxc-project/oxc/issues/27427
[#27070]: https://github.com/oxc-project/oxc/issues/27070
[#27423]: https://github.com/oxc-project/oxc/issues/27423
[#27426]: https://github.com/oxc-project/oxc/issues/27426
[#27422]: https://github.com/oxc-project/oxc/issues/27422
[#26519]: https://github.com/oxc-project/oxc/issues/26519
[#26161]: https://github.com/oxc-project/oxc/issues/26161
[#27424]: https://github.com/oxc-project/oxc/issues/27424
[#27425]: https://github.com/oxc-project/oxc/issues/27425
[#27428]: https://github.com/oxc-project/oxc/issues/27428
[#27309]: https://github.com/oxc-project/oxc/issues/27309
[#26181]: https://github.com/oxc-project/oxc/issues/26181
[#28758]: https://github.com/oxc-project/oxc/pull/28758
[#27417]: https://github.com/oxc-project/oxc/issues/27417
[#27995]: https://github.com/oxc-project/oxc/issues/27995
[plugin]: https://uikit.acusti.ca/packages/vite-plugin-react-compiler/
[changelog]: https://github.com/acusti/uikit/blob/main/packages/vite-plugin-react-compiler/CHANGELOG.md#0120
