"""Searches a built app (.apk, .aab, .ipa or .app) for Firebase, Google
sign-in, payments and AI code; exits 1 if there's any. Inner Beasties, for
children, must have none.

    python3 tool/kids_build/check.py <app>
"""
import os, re, sys, zipfile
BAD = re.compile(rb'FirebaseCore|FirebaseAuth|com/google/firebase|GIDSignIn|GoogleSignIn|com/revenuecat|RevenueCat|'
                 rb'generativelanguage\.googleapis\.com|RecaptchaEnterprise|firebaseio\.com|GOOGLE_APP_ID|com/android/billingclient')

def files(path):
    if os.path.isdir(path):
        for d, _, names in os.walk(path):
            for n in names:
                p = os.path.join(d, n)
                if BAD.search(p.encode()): yield p, b'FirebaseCore'
                elif not os.path.islink(p): yield p, open(p, 'rb').read()
    else:
        with zipfile.ZipFile(path) as z:
            for n in z.namelist(): yield n, n.encode() + b'\n' + z.read(n)

seen = 0; found = {}
for name, data in files(sys.argv[1]):
    seen += 1
    hits = {m.decode() for m in BAD.findall(data)}
    if hits: found[name] = sorted(hits)
for n, h in found.items(): print(' ', n, ', '.join(h))
if not seen: sys.exit('nothing to search')
if found: sys.exit(f'STOP: Firebase, Google sign-in, payments or AI in {len(found)} of {seen} files')
print(f'Clean: no Firebase, Google sign-in, payments or AI ({seen} files searched)')
