# Personal viewing tools. Plain Git output stays available with git --no-pager.
[core]
    pager = delta
[interactive]
    diffFilter = delta --color-only
[delta]
    dark = true
    line-numbers = true
    navigate = true
    syntax-theme = base16
    file-style = "#78a9ff bold"
    hunk-header-style = "file line-number syntax"
    hunk-header-decoration-style = "#3ddbd9 box"
[alias]
	dft = !git -C \"${GIT_PREFIX:-.}\" --no-pager -c diff.external=difft diff
