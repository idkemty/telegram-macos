# Markdown page & its parts

A paragraph with **bold**, *italic*, ~~struck~~, `code & <b>code</b>`, a [link](https://example.org/a?b=1&c=2) and a bare address https://example.org/path. AT&amp;T, 1 &lt; 2, &copy; 2026.

## Lists

- first item
- second item with $a^2 + b^2 = c^2$
  - nested item
- [x] done
- [ ] open

1. one
2. two with \(\frac{x}{y}\)

### Code

```swift
let price = "$x$ and \\(y\\)" // no formula here
print("<p>&amp;</p>")
```

> A quotation with $E = mc^2$ inside.

### Table

| Name | Value | Formula |
|:-----|------:|:-------:|
| alpha | 1 | $\alpha$ |
| beta &amp; gamma | 22 | \(\beta + \gamma\) |

### Formulas

It costs $5 or $6, that is no formula. Inline $\sqrt{x+1}$ and \(\sum_{i=1}^{n} i\) are.

$$
\int_0^1 x^2 \, dx = \frac{1}{3}
$$

### Raw HTML

<p>A raw paragraph with <b>bold</b>, <i>italic</i>, &amp; and <a href="https://example.org/raw?x=1&amp;y=2">a raw link</a>.</p>

<pre>
raw   pre  &amp; text
  kept   spaces $x$
</pre>

<details>
<summary>More &amp; more</summary>

Hidden **text** with $z_1$ and <a href='https://example.org/">quoted'>a quoted link</a>.

</details>

Inline <sub>low</sub>, <sup>high</sup>, <mark>marked</mark>, <u>under</u> and a broken <a href="https://example.org tag.

---

The last line.
