"""Shared helper for the AeonWave patch scripts in this folder."""
import os
import sys


def inside(tree, rel):
    """Resolve TREE/rel and refuse anything that resolves outside TREE."""
    root = os.path.realpath(tree)
    if not os.path.isdir(root):
        sys.exit("not a directory: %s" % tree)
    p = os.path.realpath(os.path.join(root, rel))
    if os.path.commonpath([root, p]) != root or not os.path.isfile(p):
        sys.exit("expected file missing in the tree: %s" % rel)
    return p
