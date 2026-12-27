# Guidance for coding agents

- Read and follow [CONTRIBUTING.md](CONTRIBUTING.md).
- Before starting on an issue, check for an open pull request that addresses it.
- Use [the pull request template](.github/pull_request_template.md) as the
  description and keep its headings. `gh pr create --body` and the API do not
  apply it for you.
- In the description, say what you actually ran and what you did not.
- Add changelog entries as [changelog.d/README.md](changelog.d/README.md) says,
  not in `CHANGELOG.md`.
- Run tests with `bundle exec rake test`, or `bundle exec rake unit`,
  `interface` and `lint` separately.
- When starting sessions by hand, use a temporary `HOME` and a private tmux
  server (unset `TMUX`, set `TMUX_TMPDIR` to a temporary directory), and unset
  `XDG_CONFIG_HOME` and `TMUXINATOR_CONFIG`. This leaves the user's sessions and
  projects alone.
