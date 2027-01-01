"""Relit une vidéo du banc « export= » de trailer_test.gd : une image par numéro, dans l'ordre, à la bonne taille.
usage : python3 tools/trailer_export.py prise.avi"""
import subprocess, sys
import numpy as np
f = sys.argv[1]
w, h, rate = subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries",
	"stream=width,height,r_frame_rate", "-of", "csv=p=0", f], text=True).strip().split(",")[:3]
w, h = int(w), int(h)
c = w / 24
y = int(c * 1.5)
p = subprocess.Popen(["ffmpeg", "-v", "error", "-i", f, "-vf", "format=gray", "-f", "rawvideo", "-"], stdout=subprocess.PIPE)
nums, net = [], 0
while True:
	b = p.stdout.read(w * h)
	if len(b) < w * h:
		break
	a = np.frombuffer(b, np.uint8).reshape(h, w).astype(int)
	nums.append(sum(int(a[y, int(c * (i + 4.5))] > 128) << i for i in range(16)))
	if len(nums) == 5:
		r = a[int(h * 0.6) + 50, 400:800]
		net = np.abs(np.diff(r)).mean()
d = np.diff(nums)
print(f"{w}x{h} a {rate} images/s, {len(nums)} images, {len(nums) / eval(rate):.2f} s")
print("premiere", nums[0], "derniere", nums[-1], "| repetees", int((d == 0).sum()), "| sautees", int((d > 1).sum()), "| en arriere", int((d < 0).sum()))
print("trait d'un pixel :", round(float(net)), "sur 255 (proche de 0 = image agrandie)")
