# Contributing

Use the Ruby release in `.ruby-version` and run `BUNDLE_FROZEN=true make setup`.
Read [the architecture](ARCHITECTURE.md) and [operating guide](docs/operations.md).
Open an issue before proposing a change that affects existing clients. Report
sensitive issues through [the security process](SECURITY.md).

Create a branch, add a failing regression test, implement the change and run
`make check docs`. Keep dependencies for external services optional. Document
environment variables in both README and .env.example. Use two-space Ruby
indentation and the existing Shopify RuboCop rules. For database changes run
`make integrations coverage`. Use `make ci` for the full image and load checks.
The optional extended production image has its own `make check-extended` target.

Describe compatibility, data migrations and rollback in your pull request.
Use conventional commit subjects such as `fix: handle expired jobs`. Contributions
are distributed under the [project MIT license](LICENSE).
