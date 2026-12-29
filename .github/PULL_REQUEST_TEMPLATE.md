## Summary
<!-- What does this PR change and why? -->

## Verification Checklist
- [ ] `node tests/test_js_modules.js` passes
- [ ] `qmllint --bare` reports zero `Error:` lines on modified QML files
- [ ] `./scripts/build-plasmoid.sh` succeeds
- [ ] If C++ code changed: `ctest --test-dir build --output-on-failure` passes
- [ ] Tested on KDE Plasma 6 (or noted what still needs live desktop verification)
- [ ] No proprietary fonts, personal emails, API keys, or copyrighted lyrics committed
