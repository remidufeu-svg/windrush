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


## Convertit les AVI (morceaux d'une même prise, dans l'ordre) en un seul MP4. Les AVI restent.
static func launch(parts: PackedStringArray, out: String, x264: String, audio: String, hw := true) -> bool:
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
		script_for(txt, out, game, x264, audio, hw)]) > 0


## Pas de guillemet double dans le script : Godot ne les protège pas sur la ligne de commande.
static func script_for(txt: String, out: String, game: String, x264: String, audio: String, hw := true) -> String:
	var enc := HW.duplicate() if hw else ([] as Array[String])
	enc.append("-c:v libx264 " + x264)
	var ps := "$l=%s;$o=%s;$g=%s;$w=%s;" % [_q(txt), _q(out), _q(game), _q(out.get_basename() + "_en_cours.mp4")]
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
	ps += "if($p.ExitCode -eq 0){Move-Item -LiteralPath $w -Destination $o -Force;break}}};"
	ps += "Remove-Item -LiteralPath $l,$w -ErrorAction SilentlyContinue"
	return ps


static func _q(s: String) -> String:
	return "'" + s.replace("'", "''") + "'"
