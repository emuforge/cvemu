import sys, collections
# Whether a PPM picture shows something: "yes" when it has 3 or more colours and over 2% of its
# dots are not its most common colour. For tools/pictures.sh.
try:
    d = open(sys.argv[1], 'rb').read().split(b'\n', 3)
except OSError:
    print('no'); sys.exit()
px = d[3]
c = collections.Counter(px[i:i+3] for i in range(0, len(px), 3))
n = len(px) // 3
print('yes' if len(c) >= 3 and (n - c.most_common(1)[0][1]) / n > 0.02 else 'no')
