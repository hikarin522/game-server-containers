FROM ubuntu:24.04@sha256:2198e4c65076e9cb0b3d695219df667c0e3b0072da64ca3c2648aca17dcecaf5
RUN sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/ubuntu.sources \
    && apt-get update
RUN apt-get install -y --no-install-recommends \
        gcc libc6-dev meson ninja-build patch pkg-config xz-utils dpkg-dev \
        x11-xkb-utils xkb-data x11proto-dev xtrans-dev libpixman-1-dev libxfont-dev \
        libxkbfile-dev libxau-dev libxshmfence-dev libgl-dev mesa-common-dev libdrm-dev nettle-dev
WORKDIR /src
RUN apt-get source xorg-server=2:21.1.12-1ubuntu1.9
COPY xvfb-exec-xkbcomp.patch /xvfb-exec-xkbcomp.patch
WORKDIR /src/xorg-server-21.1.12
RUN patch -p1 < /xvfb-exec-xkbcomp.patch \
    && meson setup build --buildtype=release --wrap-mode=nodownload \
        -Dxorg=false -Dxnest=false -Dglamor=false -Dudev=false -Dudev_kms=false \
        -Dsystemd_logind=false -Dxselinux=false -Dxdmcp=false -Dsecure-rpc=false \
        -Ddri1=false -Ddri2=false -Ddri3=false -Ddocs=false -Ddevel-docs=false \
        -Ddefault_font_path=built-ins \
        -Dxkb_bin_dir=/usr/bin -Dxkb_dir=/usr/share/X11/xkb -Dxkb_output_dir=/tmp \
    && meson compile -C build Xvfb \
    && install -D -m 0755 build/hw/vfb/Xvfb /out/usr/bin/Xvfb \
    && strip /out/usr/bin/Xvfb \
    && install -D -m 0755 /usr/bin/xkbcomp /out/usr/bin/xkbcomp \
    && mkdir -p /out/usr/share/X11 /out/usr/lib/x86_64-linux-gnu /out/usr/share/doc \
    && cp -a /usr/share/X11/xkb /out/usr/share/X11/ \
    && cp -a /usr/lib/x86_64-linux-gnu/libXfont2.so.2* \
        /usr/lib/x86_64-linux-gnu/libxkbfile.so.1* /usr/lib/x86_64-linux-gnu/libfontenc.so.1* \
        /out/usr/lib/x86_64-linux-gnu/ \
    && cp -a /usr/share/doc/x11-xkb-utils /usr/share/doc/xkb-data /usr/share/doc/libxfont2 \
        /usr/share/doc/libxkbfile1 /usr/share/doc/libfontenc1 /out/usr/share/doc/ \
    && install -D COPYING /out/usr/share/doc/xvfb/copyright \
    && printf '%s\n' 'xorg-server 2:21.1.12-1ubuntu1.9' > /out/usr/share/doc/xvfb/build-packages.txt \
    && dpkg-query -W -f='${Package} ${Version}\n' libfontenc1 libxfont2 libxkbfile1 x11-xkb-utils xkb-data \
        >> /out/usr/share/doc/xvfb/build-packages.txt \
    && printf '%s\n' 'xorg-server 2:21.1.12-1ubuntu1.9' 'libfontenc1 1:1.1.8-1build1' \
        'libxfont2 1:2.0.6-1+deb13u1build0.24.04.2' 'libxkbfile1 1:1.1.0-1build4' \
        'x11-xkb-utils 7.7+8build2' 'xkb-data 2.41-2ubuntu1.1' \
        | cmp - /out/usr/share/doc/xvfb/build-packages.txt
