#!/usr/bin/env -S bash
# This stub can be checked out with CRLF. Keep the final CR inside a comment;
# pipeline/.gitattributes pins the actual dispatcher to LF.
exec bash "$(dirname "${BASH_SOURCE[0]}")/pipeline/apply.sh" "$@" # CRLF
