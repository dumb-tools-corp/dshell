# Print an optspec for argparse to handle cmd's options that are independent of any subcommand.
function __fish_dsearch_global_optspecs
    string join \n frontend print-api-token ask= conversation= page= h/help V/version
end

function __fish_dsearch_needs_command
    # Figure out if the current invocation already has a command.
    set -l cmd (commandline -opc)
    set -e cmd[1]
    argparse -s (__fish_dsearch_global_optspecs) -- $cmd 2>/dev/null
    or return
    if set -q argv[1]
        # Also print the command, so this can be used to figure out what it is.
        echo $argv[1]
        return 1
    end
    return 0
end

function __fish_dsearch_using_subcommand
    set -l cmd (__fish_dsearch_needs_command)
    test -z "$cmd"
    and return 1
    contains -- $cmd[1] $argv
end

complete -c dsearch -n "__fish_dsearch_needs_command" -l ask -d 'Start a saved AI conversation with this question after opening the frontend' -r
complete -c dsearch -n "__fish_dsearch_needs_command" -l conversation -d 'Open an existing saved conversation in the frontend' -r
complete -c dsearch -n "__fish_dsearch_needs_command" -l page -d 'Open a saved web article in the frontend' -r
complete -c dsearch -n "__fish_dsearch_needs_command" -l frontend -d 'Open the bundled dsearch web application in your browser'
complete -c dsearch -n "__fish_dsearch_needs_command" -l print-api-token -d 'Print the local API token used to pair browser extensions'
complete -c dsearch -n "__fish_dsearch_needs_command" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_needs_command" -s V -l version -d 'Print version'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "config" -d 'Inspect and initialise dsearch configuration'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "answer" -d 'Answer a question from indexed documents using a local Ollama model'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "index" -d 'Manage the sparse TF-IDF + FTS5 + image OCR/VLM index'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "query" -d 'Unified filename + sparse vector + FTS5 + vision search'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "daemon" -d 'Run real-time Linux inotify file watcher & incremental indexer'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "ocr" -d 'Extract Markdown with Pix2Text, TrOCR, or legacy RapidOCR'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "doctor" -d 'Diagnose local dependencies, models, inotify watches, browser extension and worker state'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "calendar" -d 'List, create, or launch desktop calendar events'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "serve" -d 'Run the local dsearch web application service'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "search" -d 'Search files, saved web pages, conversations and generated answers'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "status" -d 'Show daemon health, active OCR/embedding queues, and pause state'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "completions" -d 'Generate shell completions (e.g. `dsearch completions fish`)'
complete -c dsearch -n "__fish_dsearch_needs_command" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and not __fish_seen_subcommand_from show path init set help" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and not __fish_seen_subcommand_from show path init set help" -f -a "show" -d 'Print the effective configuration as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and not __fish_seen_subcommand_from show path init set help" -f -a "path" -d 'Print the active configuration file path'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and not __fish_seen_subcommand_from show path init set help" -f -a "init" -d 'Create a default configuration without overwriting an existing file'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and not __fish_seen_subcommand_from show path init set help" -f -a "set" -d 'Set a supported dotted configuration key'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and not __fish_seen_subcommand_from show path init set help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from show" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from path" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from init" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from set" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from help" -f -a "show" -d 'Print the effective configuration as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from help" -f -a "path" -d 'Print the active configuration file path'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from help" -f -a "init" -d 'Create a default configuration without overwriting an existing file'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from help" -f -a "set" -d 'Set a supported dotted configuration key'
complete -c dsearch -n "__fish_dsearch_using_subcommand config; and __fish_seen_subcommand_from help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l limit -d 'Maximum number of retrieved passages used as context' -r
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l model -d 'Ollama model tag' -r
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l conversation -d 'Reuse an existing conversation as multi-turn model context' -r
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l html -d 'Write a formatted local HTML answer and include its path in the JSON response'
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l browser -d 'Generate the HTML answer and open it in the default browser'
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l stream -d 'Emit incremental Ollama token events as newline-delimited JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l json -d 'Emit a single JSON object instead of streaming formatted text to stdout'
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l no-save -d 'Do not create a saved conversation (used by the frontend chat worker)'
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -l no-grounding -d 'Allow general model knowledge instead of restricting answers to retrieved excerpts'
complete -c dsearch -n "__fish_dsearch_using_subcommand answer" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and not __fish_seen_subcommand_from sync sync-images embed stats help" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and not __fish_seen_subcommand_from sync sync-images embed stats help" -f -a "sync" -d 'Fast incremental file/doc sync + inode move recovery'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and not __fish_seen_subcommand_from sync sync-images embed stats help" -f -a "sync-images" -d 'Run local Rust OCR indexing on eligible images'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and not __fish_seen_subcommand_from sync sync-images embed stats help" -f -a "embed" -d 'Backfill local text and CLIP image vectors for existing indexed content'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and not __fish_seen_subcommand_from sync sync-images embed stats help" -f -a "stats" -d 'Show index statistics as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and not __fish_seen_subcommand_from sync sync-images embed stats help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from sync" -l no-images
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from sync" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from sync-images" -l limit -r
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from sync-images" -l retag
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from sync-images" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from embed" -l limit -r
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from embed" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from stats" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from help" -f -a "sync" -d 'Fast incremental file/doc sync + inode move recovery'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from help" -f -a "sync-images" -d 'Run local Rust OCR indexing on eligible images'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from help" -f -a "embed" -d 'Backfill local text and CLIP image vectors for existing indexed content'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from help" -f -a "stats" -d 'Show index statistics as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand index; and __fish_seen_subcommand_from help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand query" -l image -d 'Search visually similar images using a local image as the query' -r -F
complete -c dsearch -n "__fish_dsearch_using_subcommand query" -l limit -d 'Maximum number of ranked hits to return' -r
complete -c dsearch -n "__fish_dsearch_using_subcommand query" -l mode -d 'Restrict results to "all", "files" (filename/path), or "content" (body/OCR/caption)' -r
complete -c dsearch -n "__fish_dsearch_using_subcommand query" -l semantic -d 'Augment lexical search with local MiniLM and shared CLIP vectors'
complete -c dsearch -n "__fish_dsearch_using_subcommand query" -l no-semantic -d 'Disable semantic retrieval even when it is enabled in config'
complete -c dsearch -n "__fish_dsearch_using_subcommand query" -l explain -d 'Display TF-IDF/BM25 vs. vector score breakdowns for each hit'
complete -c dsearch -n "__fish_dsearch_using_subcommand query" -l plain -d 'Plain tab-separated output (`path\\tkind\\ttitle\\tsnippet`) for piping into fzf/launchers'
complete -c dsearch -n "__fish_dsearch_using_subcommand query" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand daemon" -l no-images
complete -c dsearch -n "__fish_dsearch_using_subcommand daemon" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and not __fish_seen_subcommand_from clip file help" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and not __fish_seen_subcommand_from clip file help" -f -a "clip" -d 'OCR a cliphist image and paste recognised text'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and not __fish_seen_subcommand_from clip file help" -f -a "file" -d 'OCR an image file and paste recognised text'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and not __fish_seen_subcommand_from clip file help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from clip" -l window -r
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from clip" -l math -d 'Use the dedicated formula recognizer and return LaTeX'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from clip" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from file" -l window -r
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from file" -l math -d 'Use the dedicated formula recognizer and return LaTeX'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from file" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from help" -f -a "clip" -d 'OCR a cliphist image and paste recognised text'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from help" -f -a "file" -d 'OCR an image file and paste recognised text'
complete -c dsearch -n "__fish_dsearch_using_subcommand ocr; and __fish_seen_subcommand_from help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand doctor" -l fix -d 'Apply safe local fixes (create state/model dirs, init API token, write SmolVLM manifest, clean stale locks/jobs)'
complete -c dsearch -n "__fish_dsearch_using_subcommand doctor" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and not __fish_seen_subcommand_from list add open help" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and not __fish_seen_subcommand_from list add open help" -f -a "list" -d 'List upcoming expanded events as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and not __fish_seen_subcommand_from list add open help" -f -a "add" -d 'Create a temporary .ics event and open it in the default calendar app'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and not __fish_seen_subcommand_from list add open help" -f -a "open" -d 'Open the system default calendar application'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and not __fish_seen_subcommand_from list add open help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from list" -l from -d 'Start date in YYYY-MM-DD format (defaults to today)' -r
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from list" -l days -d 'Number of days to include' -r
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from list" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from add" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from open" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from help" -f -a "list" -d 'List upcoming expanded events as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from help" -f -a "add" -d 'Create a temporary .ics event and open it in the default calendar app'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from help" -f -a "open" -d 'Open the system default calendar application'
complete -c dsearch -n "__fish_dsearch_using_subcommand calendar; and __fish_seen_subcommand_from help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand serve" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand search" -l limit -d 'Maximum number of results to return' -r
complete -c dsearch -n "__fish_dsearch_using_subcommand search" -l semantic -d 'Augment lexical search with local MiniLM and shared CLIP vectors'
complete -c dsearch -n "__fish_dsearch_using_subcommand search" -l no-semantic -d 'Disable semantic retrieval even when enabled in config'
complete -c dsearch -n "__fish_dsearch_using_subcommand search" -l explain -d 'Display TF-IDF/BM25 vs. vector score breakdowns for each hit'
complete -c dsearch -n "__fish_dsearch_using_subcommand search" -l plain -d 'Plain tab-separated output (`path\\tkind\\ttitle\\tsnippet`) for piping into fzf/launchers'
complete -c dsearch -n "__fish_dsearch_using_subcommand search" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand status" -l json -d 'Emit machine-readable JSON output'
complete -c dsearch -n "__fish_dsearch_using_subcommand status" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand completions" -s h -l help -d 'Print help'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "config" -d 'Inspect and initialise dsearch configuration'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "answer" -d 'Answer a question from indexed documents using a local Ollama model'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "index" -d 'Manage the sparse TF-IDF + FTS5 + image OCR/VLM index'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "query" -d 'Unified filename + sparse vector + FTS5 + vision search'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "daemon" -d 'Run real-time Linux inotify file watcher & incremental indexer'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "ocr" -d 'Extract Markdown with Pix2Text, TrOCR, or legacy RapidOCR'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "doctor" -d 'Diagnose local dependencies, models, inotify watches, browser extension and worker state'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "calendar" -d 'List, create, or launch desktop calendar events'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "serve" -d 'Run the local dsearch web application service'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "search" -d 'Search files, saved web pages, conversations and generated answers'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "status" -d 'Show daemon health, active OCR/embedding queues, and pause state'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "completions" -d 'Generate shell completions (e.g. `dsearch completions fish`)'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and not __fish_seen_subcommand_from config answer index query daemon ocr doctor calendar serve search status completions help" -f -a "help" -d 'Print this message or the help of the given subcommand(s)'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from config" -f -a "show" -d 'Print the effective configuration as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from config" -f -a "path" -d 'Print the active configuration file path'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from config" -f -a "init" -d 'Create a default configuration without overwriting an existing file'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from config" -f -a "set" -d 'Set a supported dotted configuration key'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from index" -f -a "sync" -d 'Fast incremental file/doc sync + inode move recovery'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from index" -f -a "sync-images" -d 'Run local Rust OCR indexing on eligible images'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from index" -f -a "embed" -d 'Backfill local text and CLIP image vectors for existing indexed content'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from index" -f -a "stats" -d 'Show index statistics as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from ocr" -f -a "clip" -d 'OCR a cliphist image and paste recognised text'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from ocr" -f -a "file" -d 'OCR an image file and paste recognised text'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from calendar" -f -a "list" -d 'List upcoming expanded events as JSON'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from calendar" -f -a "add" -d 'Create a temporary .ics event and open it in the default calendar app'
complete -c dsearch -n "__fish_dsearch_using_subcommand help; and __fish_seen_subcommand_from calendar" -f -a "open" -d 'Open the system default calendar application'
