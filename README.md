# Andrew Patton’s github user page source

[![Build Status](https://travis-ci.org/acusti/acusti.github.io.svg?branch=master)](https://travis-ci.org/acusti/acusti.github.io)

## First time use

_If you’re having ruby troubles on macOS, [check here](https://stackoverflow.com/a/71034303/333625)._

1. Run `yarn` or `npm install` from the root directory
2. Run `bundle install` from the root directory to install gem dependencies

## Workflow

To build the production JS and CSS bundles:

```bash
yarn build
```

The stylesheets are plain CSS with [native nesting](https://developer.mozilla.org/en-US/docs/Web/CSS/CSS_nesting),
so they need a 2023 or newer browser. The sources are `styles/style.css` and
`styles/Pesto.css` (used only by the resume), and [esbuild](https://esbuild.github.io/)
bundles and minifies them into `css/`, inlining the fonts and SVG icons. The
compiled files are committed, so run `yarn build` after changing a stylesheet.

Jekyll needs a UTF-8 locale. If your shell doesn’t set one, prefix the commands
below with `LANG=en_US.UTF-8`.

To start the jekyll server with development configuration, drafts support, and CSS regeneration:

```bash
yarn serve
```

To start the jekyll server with production configuration:

```bash
yarn serve:prod
```

## Analytics

We use [counterscale](https://counterscale.dev/) for analytics. The dashboard is publically available at: https://counterscale-6p7.pages.dev/dashboard?site=acusti.ca

## License

<p xmlns:dct="http://purl.org/dc/terms/" xmlns:vcard="http://www.w3.org/2001/vcard-rdf/3.0#">
  <a rel="license"
     href="http://creativecommons.org/publicdomain/zero/1.0/">
    <img src="http://i.creativecommons.org/p/zero/1.0/88x31.png" style="border-style: none;" alt="CC0" />
  </a>
  <br />
  To the extent possible under law,
  <a rel="dct:publisher"
     href="https://acusti.ca">
    <span property="dct:title">Andrew Patton</span></a>
  has waived all copyright and related or neighboring rights to
  <span property="dct:title">acusti.ca</span>.
This work is published from:
<span property="vcard:Country" datatype="dct:ISO3166"
      content="CA" about="https://acusti.ca">
  Canada</span>.
</p>
