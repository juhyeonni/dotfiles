on open theFiles
	set args to ""
	repeat with f in theFiles
		set args to args & " " & quoted form of POSIX path of f
	end repeat
	do shell script "\"$HOME/.local/bin/open-in-nvim\"" & args & " >/dev/null 2>&1 &"
end open
