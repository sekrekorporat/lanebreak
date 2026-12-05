# HANDOFF (top = newest)

## Round 1 (DEVELOPER = job w4, 5 Dec 2026) → v1
- State: master builds, selftest 16/16, release v1 (Linux + Windows x86_64, built not launched on ARM).
- Next round should start with: PLAN.md round 2 (movement + camera ruler vs footage), and
  * rename Valve-like objective words (Guardian/Walker/Patron, "Souls") to our own terms (PLAN.md hard rule);
  * gun hold pose (box gun points down-forward in Pistol_Idle; tune BoneAttachment rotation or use Pistol_Aim_* clips);
  * death cam (the camera stares at the floor while dead);
  * map dressing: tall plain walls read as a corridor; footage has open, lit streets with props.
- Not done: networking (ENet LAN), deferred — see iter_01/dev.md Decisions.
- Tools: fixed views via /work/deadlock/loop/tools/shots.sh (now ~3 min thanks to render-only-near-shots);
  clips via `-- --demo --clip=a,b,fps --shotdir=DIR` then ffmpeg (see /tmp/lb_clip.sh pattern in iter_01/dev.md).
