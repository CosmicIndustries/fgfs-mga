# shellcheck shell=bash
# Source this to run one program on the Mesa in ~/opt (nothing system-wide changes):
#   . ~/builds/fgfs-mga-repo/gpu-gl/mesa-env.sh            # Mesa from the prefix, normal GL version
#   MESA_RAISE_GL=1 . ~/builds/fgfs-mga-repo/gpu-gl/mesa-env.sh   # also raise GL to 4.3 core + compute (FlightGear next)
# Undo: close the shell (or `unset` the variables below). Nothing is written anywhere.
MESA_PREFIX=${MESA_PREFIX:-$HOME/opt/mesa-26.2.8}
if [ -f "$MESA_PREFIX/share/glvnd/egl_vendor.d/50_mesa.json" ]; then
  export LD_LIBRARY_PATH="$MESA_PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export LIBGL_DRIVERS_PATH="$MESA_PREFIX/lib/dri"
  export __EGL_VENDOR_LIBRARY_FILENAMES="$MESA_PREFIX/share/glvnd/egl_vendor.d/50_mesa.json"
  export GBM_BACKENDS_PATH="$MESA_PREFIX/lib/gbm"
  export __GLX_VENDOR_LIBRARY_NAME=mesa
else
  echo "mesa-env.sh: no Mesa in $MESA_PREFIX, using the system Mesa" >&2
fi
if [ "${MESA_RAISE_GL:-0}" = 1 ]; then
  # Panfrost reports GL 3.1 because the Mali has no geometry or tessellation shaders. FlightGear next's HDR renderer
  # uses neither (it takes its compute path), so ask Mesa for a 4.3 core context and the compute extension.
  export MESA_GL_VERSION_OVERRIDE=4.3FC MESA_GLSL_VERSION_OVERRIDE=430 MESA_EXTENSION_OVERRIDE="+GL_ARB_compute_shader"
fi
