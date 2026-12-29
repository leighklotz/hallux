# LLM-EMACS-HELPER.SH(1)

## NAME

`llm-emacs-helper.sh` — interface Emacs buffer or region text with an LLM through the Hallux `ask`/`answer` pipeline.

## SYNOPSIS

```sh
llm-emacs-helper.sh -h
llm-emacs-helper.sh USE_CASE MAJOR_MODE PROMPT...
```

The helper reads the input text from standard input. The user prompt is supplied as command-line arguments, not as standard input.

## DESCRIPTION

The helper selects a prompt for the requested use case, derives a language name from the Emacs major mode, and runs the input through:

```sh
ask "${PROMPT}" | answer
```

It writes the resulting text to standard output. The Emacs Lisp package `llm.el` supplies the selected region, or the whole buffer when no region is selected, through `shell-command-on-region`.

## ARGUMENTS

- `USE_CASE`: One of `rewrite`, `ask`, `write`, `summarize`, `complete`, `todo`, or `vibe-emacs`.
- `MAJOR_MODE`: The Emacs major-mode symbol name, such as `emacs-lisp-mode`, `sh-mode`, `python-mode`, `c-mode`, `c++-mode`, or `markdown-mode`.
- `PROMPT...`: The user instructions or question. All remaining arguments are joined with spaces. `llm.el` normally passes the prompt as one shell-quoted argument.
- `-h`: Print usage information and exit successfully.

At least a use case, a major mode, and a prompt argument are required. Missing arguments produce usage text and an error exit.

## USE CASES

| Use case | Request sent to the LLM | Output post-processing |
|---|---|---|
| `rewrite` | Rewrite the buffer contents according to the user instructions, without unrelated changes. | None |
| `todo` | Rewrite the buffer to address its `todo` items, without unrelated changes. | Adds mode-specific comment prefixes using the reordering filter. |
| `ask` | Answer the user's question about the buffer contents. | None |
| `write` | Write a response according to the user instructions and the buffer contents. | None |
| `summarize` | Summarize the buffer text, using the user prompt as additional instructions. | None |
| `complete` | Complete the buffer code, using the user prompt as additional instructions. | None |
| `vibe-emacs` | Output an Emacs Lisp S-expression that carries out the instructions; use Lisp comments for non-code text. | Passes the result through the script's `unfence_code` filter. |

An unknown use case prints an error containing the major mode, derived language name, and use case, then exits with status 1.

## MAJOR MODE MAPPING

The derived `MODE_LANG` value is inserted into the LLM prompt.

| Emacs major mode | Derived language |
|---|---|
| `sh-mode` | `Shell` |
| `emacs-lisp-mode` | `Emacs Lisp` |
| Other `*lisp*-mode` names | `Lisp` |
| `python*-mode` names | `Python` |
| `c-mode` | `C` |
| `c++-mode` | `C+` |
| Any other mode | The major-mode name with `-mode` removed |

For the `todo` reordering filter, the comment prefixes are:

| Emacs major mode | Prefix |
|---|---|
| `sh-mode` | `# ` |
| Lisp modes, including `emacs-lisp-mode` | `;;; ` |
| `python*-mode` names | `# ` |
| `c-mode`, `c++-mode` | `// ` |
| `markdown-mode` | Empty |
| Any other mode | The script's fallback emoji |

The reordering filter uses awk's `print comment_seq, $0`; consequently, awk's output field separator is also inserted between the prefix and the original line.

## INPUT

Standard input is read in full and cached in a temporary file created with `mktemp`. The temporary file is removed by an `EXIT` trap. Empty input is valid; for example, `llm-quick` supplies an empty region when asking for a concise answer at point.

## OUTPUT

On success, the LLM pipeline's plain-text result is written to standard output. The result is captured with shell command substitution, which removes trailing newlines, and is then printed with `printf "%s\n"`.

For `todo`, the result is modified by the comment-prefix reordering filter. For `vibe-emacs`, it is passed through the experimental unfencing filter. Other use cases print the captured result directly.

If the captured result is empty, the helper copies the original standard input to standard output and exits with status 1.

The helper's own usage text and unknown-use-case error are written to standard output. Diagnostics from the `ask` or `answer` pipeline may be written to standard error.

## ENVIRONMENT

- `HX_HOME`: The script sets this to `$HOME/wip/answer`, sources `${HX_HOME}/bin/commands/hx-bootstrap.sh`, and runs `hx core`. This provides the `ask` and `answer` pipeline commands.
- `DEBUG`: If non-empty, the helper prints the environment and its original arguments in a subshell before processing the request. This debug output is written to standard output and can therefore contaminate output consumed by `llm.el`.

## EXIT STATUS

| Status | Meaning |
|---|---|
| 0 | `-h` was requested, or the LLM pipeline returned a non-empty result. |
| 1 | Arguments were missing, the use case was unknown, or the captured LLM result was empty. |

## LLM.EL INTEGRATION

`llm.el` constructs the external command from `llm-rewrite-script-path`, the use case, the current major-mode name, and the prompt. Each argument is quoted with `shell-quote-argument`. The default script path is:

```text
~/wip/llamafiles/llm_el/llm-emacs-helper.sh
```

The region is sent as standard input. Principal mappings are:

| `llm.el` command | Helper use case | Result handling |
|---|---|---|
| `llm-ask` | `ask` | Display in `*llm-ask*` |
| `llm-summarize-buffer` | `summarize` | Display in `*llm-summary*` |
| `llm-write` | `write` | Display in `*llm-write*` |
| `llm-insert`, `llm-quick` | `write` | Insert or replace at the requested location |
| `llm-rewrite` | `rewrite` | Replace the region and show a merge-file diff in `smerge-mode` |
| `llm-todo` | `todo` | Replace the region and show a merge-file diff in `smerge-mode` |
| `llm-vibe-emacs` | `vibe-emacs` | Display in `*vibe-emacs*` |

Commands such as `llm-explain-output`, `llm-apropos`, `llm-describe-function`, `llm-describe-variable`, and `llm-view-lossage` indirectly use the `ask` use case. The helper also accepts `complete`, although the examined `llm.el` has no direct caller for that use case.

`llm-via-script-path` refers to a separate `via.sh` script used by `llm-load-model`; it is not part of the `llm-emacs-helper.sh` interface.

## EXAMPLES

Print usage:

```sh
llm-emacs-helper.sh -h
```

Ask a question about Emacs Lisp text supplied on standard input:

```sh
printf '%s\n' '...(code or text)...' |
  llm-emacs-helper.sh ask emacs-lisp-mode 'What does this code do?'
```

Rewrite shell text supplied on standard input:

```sh
printf '%s\n' '...(shell code)...' |
  llm-emacs-helper.sh rewrite sh-mode 'Add error handling'
```

## NOTES

The script header states that it must be sourced, not executed, and that `hx core` should be used for a non-interactive script. Nevertheless, the examined `llm.el` builds and invokes it as an external shell command. This sourcing requirement should be preserved when changing the integration.

The script marks `unfence_code` as needing work; the `vibe-emacs` output filter should therefore be considered experimental.

## SEE ALSO

`llm.el`, `hx-bootstrap.sh`, Hallux `ask` and `answer`, `smerge-mode`.
