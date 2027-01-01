/* SPDX-License-Identifier: GPL-2.0-or-later */
/*
 * OrbitVM does not ship Henge's optional Mac-app translation layer yet.
 * HengeVM expects this process-wide flag to exist; keep it false until that
 * layer is added as a separate feature.
 */
#include <stdatomic.h>
_Atomic int henge_tl_ran = 0;
