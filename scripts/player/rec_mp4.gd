extends RefCounted
## Copie MP4 des vidéos, dans un processus séparé (Windows, si ffmpeg est installé).
## Tant que le jeu tourne, la conversion est tenue sur un huitième des processeurs, en priorité
## la plus basse : elle ne doit pas coûter d'images par seconde. Le jeu fermé, elle les prend tous.

## Encodeurs de carte graphique, du moins gênant au plus gênant : la puce AMD intégrée des portables
## laisse la carte du jeu tranquille, NVENC tourne sur celle-ci. En dernier, le processeur.
const HW: Array[String] = [
	"-c:v h264_amf -usage transcoding -quality quality -rc cqp -qp_i 16 -qp_p 18 -qp_b 18 -profile:v high",
	"-c:v h264_nvenc -preset p7 -tune hq -rc vbr -cq 16 -b:v 0 -maxrate 200M -bufsize 400M -spatial-aq 1 -profile:v high",
]
const FILTER := "-vf scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=yuv420p -color_primaries bt709 -color_trc bt709 -colorspace bt709 -color_range tv"


## Convertit les AVI (morceaux d'une même prise, dans l'ordre) en un seul MP4.
## trash_secs : durée filmée ; si elle est donnée, les AVI vont à la corbeille une fois le MP4 vérifié.
static func launch(parts: PackedStringArray, out: String, x264: String, audio: String, hw := true, trash_secs := 0.0, erase := false) -> bool:
	if OS.get_name() != "Windows" or parts.is_empty():
		return false
	var txt := out.get_basename() + ".txt"
	var f := FileAccess.open(txt, FileAccess.WRITE)
	if f == null:
		return false
	for p in parts:
		f.store_line("file '%s'" % p.get_file().replace("'", "'\\''"))
	f.close()
	var game := OS.get_executable_path().get_file().get_basename()
	return OS.create_process("powershell.exe", ["-NoProfile", "-WindowStyle", "Hidden", "-Command",
		script_for(txt, out, game, x264, audio, hw) + (trash_for(parts, out, trash_secs, erase) if trash_secs > 0.0 else "")]) > 0


## Pas de guillemet double dans le script : Godot ne les protège pas sur la ligne de commande.
static func script_for(txt: String, out: String, game: String, x264: String, audio: String, hw := true) -> String:
	var enc := HW.duplicate() if hw else ([] as Array[String])
	enc.append("-c:v libx264 " + x264)
	var ps := "$ok=$false;$l=%s;$o=%s;$g=%s;$w=%s;" % [_q(txt), _q(out), _q(game), _q(out.get_basename() + "_en_cours.mp4")]
	ps += "$e=(Get-Command ffmpeg -ErrorAction SilentlyContinue).Source;"
	ps += "if(-not $e){$e=(Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Microsoft\\WinGet\\Packages') -Recurse -Filter ffmpeg.exe -ErrorAction SilentlyContinue|Select-Object -First 1).FullName};"
	# les derniers processeurs : les coeurs économes sur les puces qui en ont
	ps += "$me=Get-Process -Id $PID;$me.PriorityClass='Idle';$all=$me.ProcessorAffinity.ToInt64();"
	ps += "$n=[Environment]::ProcessorCount;$few=[long]0;for($i=$n-[Math]::Max(1,[Math]::Floor($n/8));$i -lt $n;$i++){$few=$few -bor ([long]1 -shl $i)};"
	ps += "$h=[Math]::Max(1,[Math]::Floor($n/2));$d=[string][char]34;"
	ps += "function Mask{if(Get-Process -Name $g -ErrorAction SilentlyContinue){$few}else{$all}};"
	ps += "if($e){foreach($c in @(%s)){" % ",".join(enc.map(_q))
	ps += "$m=Mask;$me.ProcessorAffinity=[IntPtr]$m;"   # ffmpeg en hérite dès son lancement
	ps += "$a='-nostdin -y -hide_banner -loglevel error -threads '+$h+' -f concat -safe 0 -i '+$d+$l+$d+' %s -threads '+$h+' '+$c+' %s -movflags +faststart '+$d+$w+$d;" % [FILTER, audio]
	ps += "$p=Start-Process -FilePath $e -ArgumentList $a -PassThru -NoNewWindow;$null=$p.Handle;try{$p.PriorityClass='Idle';$p.ProcessorAffinity=[IntPtr]$m}catch{};"
	ps += "while(-not $p.WaitForExit(2000)){$k=Mask;if($k -ne $m){try{$p.ProcessorAffinity=[IntPtr]$k;$m=$k}catch{}}};"
	ps += "if($p.ExitCode -eq 0){Move-Item -LiteralPath $w -Destination $o -Force;$ok=$?;break}}};"
	ps += "Remove-Item -LiteralPath $l,$w -ErrorAction SilentlyContinue;"
	return ps


## Suite du script : AVI à la corbeille, seulement si l'image du MP4 dure le temps filmé. Au moindre
## doute (durée illisible, corbeille désactivée ou trop petite : Windows effacerait pour de bon), ils restent.
## erase : film entier du mode trailer, 20 Go d'AVI : effacés pour de bon, la corbeille remplirait le disque.
static func trash_for(parts: PackedStringArray, out: String, secs: float, erase := false) -> String:
	var dir := out.get_base_dir()
	var files := PackedStringArray()
	for p in parts:
		files.append(_q(dir.path_join(p.get_file()).replace("/", "\\") if OS.get_name() == "Windows" else dir.path_join(p.get_file())))
	var ps := "if($ok){$avi=@(%s);$inv=[Globalization.CultureInfo]::InvariantCulture;$s=0.0;" % ",".join(files)
	ps += "$b=Join-Path (Split-Path $e) ((Split-Path $e -Leaf) -replace 'ffmpeg','ffprobe');"
	ps += "$r=[string](& $b -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 $o);"
	ps += "if([double]::TryParse($r.Trim(),[Globalization.NumberStyles]::Float,$inv,[ref]$s) -and [Math]::Abs($s-%.3f) -lt 0.5){" % secs
	if erase:
		return ps + "Remove-Item -LiteralPath $avi}}"
	ps += "$mb=(Get-Item -LiteralPath $avi|Measure-Object Length -Sum).Sum/1MB;"
	ps += "$v=[regex]::Match((Get-Volume -FilePath (Get-Item -LiteralPath $o).FullName).UniqueId,'\\{.*\\}').Value;"
	ps += "$c=Get-ItemProperty ('HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\BitBucket\\Volume\\'+$v) -ErrorAction SilentlyContinue;"
	ps += "if($v -and $c -and $c.NukeOnDelete -eq 0 -and $c.MaxCapacity -gt $mb){Add-Type -AssemblyName Microsoft.VisualBasic;"
	ps += "foreach($f in $avi){[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($f,'OnlyErrorDialogs','SendToRecycleBin')}}}}"
	return ps


static func _q(s: String) -> String:
	return "'" + s.replace("'", "''") + "'"
