#!/bin/bash

# Script to interface with an LLM from Emacs major modes for code/text manipulation.
# Handles use cases like rewriting, summarizing, completion, and question answering.
#
# Copyright (C) 2024-2025 Leigh L. Klotz, Jr.
# Licensed under the GNU AFFERO GENERAL PUBLIC LICENSE Version 3, 19 November 2007.
# See LICENSE file for details.

SCRIPT_DIR="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"

#HX_HOME=$HOME/wip/answer for ask/answer
HX_HOME=/opt/hallux
# Must be sourced, not executed. Use hx core for a non-interactive script.
# source "${HX_HOME}/bin/commands/hx-bootstrap.sh"
source "${HX_HOME}/hx-bootstrap.sh"
hx core

: "${DEBUG:=}"

# Enable debugging output if the DEBUG variable is set.
if [ -n "${DEBUG}" ]; then
    (env; printf "\n%s\n" "${*}")
fi

# Usage: llm-emacs-helper.sh use-case major-mode prompt
# Input is read from stdin and appended to the ask prompt as context.
function usage {
  echo "Usage: $0 -h | use-case major-mode prompt"
  echo "  use-case:  One of: rewrite, ask, write, summarize, complete, todo, vibe-emacs"
  echo "  input:     Read from stdin and appended to the ask prompt as context."
}

if [[ $# -lt 1 ]]; then
  usage
  exit 1
fi

USE_CASE="$1"; shift

if [[ "${USE_CASE}" == "-h" ]]; then
  usage
  exit 0
fi

if [[ $# -lt 2 ]]; then
  usage
  exit 1
fi

# Function to reorder code by adding a comment sequence before each line, except within code fences.
# This now uses a more concise and readable awk script.
function reorder_code {
  local comment_seq="$1"
  awk -v comment_seq="$comment_seq" '
    {
      if ($0 ~ /^```/) {
        in_code_fence = !in_code_fence
      }
      if (!in_code_fence) {
        print comment_seq, $0
      } else {
        print $0
      }
    }
  '
}

# Function to calculate the comment prefix based on the major mode.
function calculate_comment_prefix {
    local major_mode="$1"
    case "$major_mode" in
        sh-mode)      echo "# "   ;;
        *lisp*-mode)  echo ";;; " ;;
        python*-mode) echo "# "   ;;
        c-mode)       echo "// "  ;;
        c\+\+-mode)   echo "// "  ;;
        markdown-mode) echo "" ;;
        *) echo "🤖" ;;
    esac
}

# Function to calculate the language name based on the major mode.
function calculate_mode_lang {
    local major_mode="$1"
    case "$major_mode" in
        sh-mode)      echo "Shell"   ;;
        emacs-lisp-mode)  echo "Emacs Lisp" ;;
        *lisp*-mode)  echo "Lisp" ;;
        python*-mode) echo "Python"   ;;
        c-mode)       echo "C"  ;;
        c\+\+-mode)   echo "C+"  ;;
        *)            echo "${major_mode/-mode/}"  ;;
    esac
}

# Function to unfence code and ignore the rest
# TODO: Needs work
function unfence_code {
    awk '/^```.*$/ { flag = 1; next } /^```$/ { flag = 0; next } flag { print }'
}

# Process the use case and put each instruction in the user prompt.
MAJOR_MODE="$1"; shift
MODE_LANG="$(calculate_mode_lang "${MAJOR_MODE}")"
USER_PROMPT="${*}"
REORDER_CODE=""
UNFENCE_CODE=""

case "$USE_CASE" in
  rewrite)
    PROMPT="Re-write the following Emacs ${MODE_LANG} buffer contents according to these user instructions. Do not make unrelated changes.
${USER_PROMPT}"
    REORDER_CODE=""
    ;;

  todo)
    PROMPT="Re-write the following Emacs ${MODE_LANG} to address the 'todo' items, following these user instructions. Do not make unrelated changes.
${USER_PROMPT}"
    REORDER_CODE=1
    ;;

  ask)
    PROMPT="Answer the user question about the following Emacs ${MODE_LANG} buffer content. Question: ${USER_PROMPT}"
    ;;

  write)
    PROMPT="Write a response according to these user instructions and the following Emacs ${MODE_LANG} buffer contents.
${USER_PROMPT}"
    ;;

  vibe-emacs)
    PROMPT="Write and output an Emacs Lisp S-expression response that will carry out these user instructions on the Emacs ${MODE_LANG} mode buffer. Use Emacs Lisp comments for any text that is not the code to execute.
${USER_PROMPT}"
    UNFENCE_CODE=1
    ;;

  summarize)
    PROMPT="Summarize the following Emacs ${MODE_LANG} buffer text. ${USER_PROMPT}"
    ;;

  complete)
    PROMPT="Complete the Emacs ${MODE_LANG} buffer code. ${USER_PROMPT}"
    ;;

  *)
    printf 'ERROR: MAJOR_MODE=%s; MODE_LANG=%s; unknown use case=%s\n' \
      "${MAJOR_MODE}" "${MODE_LANG}" "${USE_CASE}"
    exit 1
    ;;
esac

# Create a temporary file to store the input.
INPUT_TEMPFILE=$(mktemp)
trap "rm \"${INPUT_TEMPFILE}\"" EXIT
cat > "${INPUT_TEMPFILE}"

# Execute the Hallux ask/answer pipeline and capture plain-text output.
result="$(
  cat "${INPUT_TEMPFILE}" |
    ask "${PROMPT}" |
    answer
)"

# If the LLM pipeline returns an empty result, exit with an error.
if [ -z "${result}" ]; then
    cat "${INPUT_TEMPFILE}"
    exit 1
fi

# Reorder code with comments if the REORDER_CODE flag is set.
if [ -n "$REORDER_CODE" ]; then
  comment_prefix=$(calculate_comment_prefix "${MAJOR_MODE}")
  # printf "before reorder: result=%s\n" "${result}"
  printf "%s\n" "${result}" | reorder_code "${comment_prefix}"
elif [ -n "$UNFENCE_CODE" ]; then
  printf "%s\n" "${result}" | unfence_code
else
  printf "%s\n" "${result}"
fi
