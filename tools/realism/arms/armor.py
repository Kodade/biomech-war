"""Original Infiltrator gauntlet. Dimensions in the common weapon-space mm."""


def gauntlet(surfaces, elbow, wrist, fore, twist, upper, front, grip, radius, hand, left):
    seal, plate, rim, light = surfaces
    d = (wrist - elbow).normalized()
    across = d.cross(front)
    length = (wrist - elbow).length

    def point(t, x=0, z=0):
        return wrist - d * t + across * x + front * z

    # Flexible continuous liner. Only the upper boot stretches with camera fit.
    rows = []
    for t, r, weights in [
        (length + 93, 46, {upper: 1}), (length, 44, {upper: .5, fore: .5}),
        (length - 35, 43, {fore: 1}), (length * .5, 37, {fore: 1}),
        (length * .35, 33, {fore: .5, twist: .5}), (52, 31, {twist: 1}),
        (22, 30, {twist: 1}), (6, 29, {twist: .76, hand: .24}),
    ]:
        rows.append((point(t), r, r * .96, weights))
    # Accordion boot stretches across the elbow as the support arm reaches.
    # Match the liner weights at each end to keep the pleats attached.
    pleats = []
    for j in range(12):
        for offset, flare in [(.03, 0), (.22, 3), (.58, 3), (.8, 1)]:
            f = (j + offset) / 12
            w = .5 + .5 * f
            r = 44 + 2 * f + flare
            pleats.append((point(length + 93 * f), r, r * .96, {upper: w, fore: 1 - w}))
    seal.loft([rows[0]] + pleats[::-1] + rows[1:], front, 32)
    for t in range(10, 48, 5):
        r = 31 + .05 * t
        seal.loft([(point(t + a), r + k, r + k - 1, {twist: 1})
                   for a, k in [(2, -3), (1, 0), (-1, 0), (-2, -3)]], front, 32)

    # Each chamfered shell section has a single bone, including its return lip.
    # Taper under the next plate so the overlap stays visible in silhouette.
    for i in range(6):
        start = 31 + 43 * i
        r = 37 + 2.25 * i
        weight = {twist if i < 2 else fore: 1}
        profile = [(0, -6), (2, -1), (5, 0), (9, 0), (12, -1),
                   (42, -2), (50, -3), (55, -6)]
        plate.loft([(point(start + a), r + k, r + k - 1, weight)
                    for a, k in profile], front, 12)
        rim.loft([(point(start + a), r + k, r + k - 1, weight)
                  for a, k in [(3, -2), (4, .25), (5, .25), (6, -2)]], front, 12)
        # Raised dorsal spine with a split inset and twin recessed pins.
        def panel(surface, x, z, width, height, offset, span):
            surface.loft([(point(start + offset + span * t, x, z - 2 * t),
                           width * scale, height * scale, weight)
                          for t, scale in [(0, .62), (.08, .98), (.18, 1),
                                           (.83, 1), (.96, .86), (1, .55)]], across, 8)

        panel(plate, 0, r - 1, 19, 5, 7, 35)
        if i in (0, 3):
            panel(seal, 0, r + 3, 9, 1.6, 12, 24)
        if i == 0:
            for x, span in [(-5, 15), (12, 4)]:
                panel(light, 0, r + 4.5 - x * .055, 2.1, .8, 19 + x, span)
        elif i == 3:
            for x in [-4, 0, 4]:
                panel(rim, x, r + 3.8, 1.2, 1, 16, 16)
        else:
            # Cross-cut cooling slots with a raised leading edge.
            for a in (18, 25, 32):
                z = r + 3.75 - (a - 7) * .055
                panel(seal, 0, z, 11, 1, a, 3)
                panel(rim, 0, z + .1, 9, .7, a - 1, 1)
        for x in [-13, 13]:
            p = point(start + 14, x, r)
            rim.loft([(p + front * a, w, w, weight)
                      for a, w in [(0, 2.4), (2, 2.4), (2.5, 1.8)]], across, 6)

    # Individual knuckle shields stay on the dorsal side of the contact shell.
    for y in [-29, -10, 10, 29]:
        x = radius + 15 - .005 * y * y
        end = 15 if left else 25
        axis = grip(0, 1, 0) - grip(0, 0, 0)
        plate.loft([(grip(x + dx, y, t), w, h, {hand: 1})
                    for t, w, h, dx in [(-11, 5, 2, -4), (-7, 8, 5, -2),
                                        (1, 9, 5, 0), (end - 4, 8, 5, 0),
                                        (end, 6, 3, -3)]], axis, 8)
