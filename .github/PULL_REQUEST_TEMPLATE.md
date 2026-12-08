<!-- What does this change, and why? Link the issue it fixes or the one where the feature was agreed. -->

## Checklist

- [ ] A test reproduces the bug or exercises the feature, citing the Arazzo specification section it follows.
- [ ] `swift test` and `swift build -c release` pass.
- [ ] `swift-format lint --strict` reports nothing (swift-format 6.3).
- [ ] `swift test --package-path Architecture` passes (macOS).
- [ ] DocC comments, `README.md` and `site/index.html` are updated for any API or behaviour change.
- [ ] A deliberate deviation from the specification is in the README and the validation rules; any API break is called out here.
