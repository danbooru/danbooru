# syntax=docker/dockerfile:1.29.0@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

# Build:
#
#   git archive HEAD | docker buildx build - --tag danbooru --load --build-arg SOURCE_COMMIT=$(git rev-parse HEAD)
#
# Run:
#
#   # Run the Danbooru webserver. Run Postgres first because a database is necessary for Danbooru to function.
#   docker run --rm -it --network host -e POSTGRES_USER=danbooru -e POSTGRES_HOST_AUTH_METHOD=trust -v $PWD/danbooru-postgres:/var/lib/postgresql ghcr.io/danbooru/postgres:18.6 -c listen_addresses=localhost
#   docker run --rm -it --network host -v $PWD:/danbooru danbooru
#
#   # Run a Bash or Ruby shell inside the Danbooru container (for development or debugging).
#   docker run --rm -it --network host -v $PWD:/danbooru danbooru bash
#   docker run --rm -it --network host -v $PWD:/danbooru danbooru bin/rails console
#
# See https://github.com/danbooru/danbooru/wiki/Docker-Guide for more details.
#
# Stages:
#
#   ubuntu
#   └── base                      runtime apt packages
#       ├── build-base            compilers (g++, make, git)
#       │   ├── build-ruby ───────── build-gems     bundle install, dtext
#       │   ├── build-mozjpeg ────── build-vips
#       │   ├── build-ffmpeg
#       │   ├── build-exiftool
#       │   ├── build-openresty
#       │   └── build-node ───────── build-assets   npm ci, webpack
#       └── runtime-base          ENV settings, /images, ENTRYPOINT/CMD
#           ├── danbooru-base     COPY from build-ffmpeg, build-exiftool, build-openresty, build-vips, build-ruby,
#           │   │                 build-gems, and build-assets (public/packs)
#           │   └── danbooru-app  COPY . /danbooru
#           │       ├── build-bootsnap  fill the Bootsnap cache, test that everything works
#           │       └── production      COPY the Bootsnap cache from build-bootsnap  => production image
#           └── development-base  dev apt packages, sudo
#               └── development   COPY /usr/local and gems from danbooru-base, node from build-node,
#                                 node_modules from build-assets, /danbooru from production  => development image
#
# development-base is built on runtime-base, not danbooru-base, so that the dev packages aren't reinstalled every
# time the build outputs change.

# You must also update .ruby-version and the Gemfile when updating the Ruby version.
# These versions are used by bin/danbooru-dev-entrypoint to detect whether the current installed docker containers are outdated
ARG RUBY_VERSION="4.0.10"
ARG RUBY_MAJOR_VERSION="4.0"
ARG RUBY_SHA256="b53eef3371fa5d3e3b74340edcd015f06d5d8853968d4e539a5264fce41ed9f1"

# The comments above these ARGs help renovate figure out where to check for new versions of these dependencies.
#
# Update the *_SHA256 checksums of the downloads when you update the versions, or else the build will fail. Use the
# checksums the project publishes when it has them (Ruby and Node do), or `curl -fsSL <url> | sha256sum`. Renovate
# updates the checksums itself for `# github-release:` dependencies, which are downloaded from GitHub release attachments.
# Their versions are the full release tag names (e.g. `v8.18.7`), because Renovate looks up the releases by tag name.
# github: mozilla/mozjpeg
ARG MOZJPEG_VERSION="4.1.5"
ARG MOZJPEG_SHA256="9fcbb7171f6ac383f5b391175d6fb3acde5e64c4c4727274eade84ed0998fcc1"
# github-release: libvips/libvips
ARG VIPS_VERSION="v8.18.8"
ARG VIPS_SHA256="7871fc98498d90879d866b7de46cb52209dc859de7662dd6f596e7b0ff95014b"
# github: FFmpeg/FFmpeg
ARG FFMPEG_VERSION="9.1"
ARG FFMPEG_SHA256="0ac7c9b9806b58eda00a528dcba316a2f33d291d949438900efa811d04b051bd"
# github: exiftool/exiftool
ARG EXIFTOOL_VERSION="13.65"
ARG EXIFTOOL_SHA256="540b8f51ab3ac610742b19229cafc3e2bf264ad8b7b99333b0a3947b5e30f22a"
# github-release: openresty/openresty
ARG OPENRESTY_VERSION="v1.31.9.1"
ARG OPENRESTY_SHA256="71d49935bdc186dafc1f4b0a8ba44dba1bf4abc8ca52d4621f2039ec8fdcc95f"
ARG NODE_VERSION="26.14.0"
ARG NODE_SHA256_AMD64="9d71dc178e15eb59247e7acfc863b1ad501d0c8feffbec81ff775d43cfb0e8f1"
ARG NODE_SHA256_ARM64="99064162db575e6a4cf77a6c34ea278b41d535808078766ec6ebd833915e872b"
# github: cli/cli
ARG GH_VERSION="2.107.0"
ARG GH_SHA256_AMD64="3ff57ee1d323cf8ccb836f8fa4e59b9490aec0ebf596478e90f2ddd796bbb270"
ARG GH_SHA256_ARM64="2aa49071b5cc4665ae6f3af7d513f874fa9a648daf0aa4107f0630444ffbca1f"
ARG UBUNTU_VERSION="resolute-20261123@sha256:b07ec31cd46a4745587d36604848317f140c496021be57db04360ed4835804a8"
# Remember to update the UBUNTU_SNAPSHOT ARG below when UBUNTU_VERSION is updated, then run bin/build-docker-image and
# commit the updated docker/apt-lock/ lockfiles.
ARG UBUNTU_SNAPSHOT="20261123T000000Z"


# The base layer for everything.
FROM ubuntu:$UBUNTU_VERSION AS base
SHELL ["/bin/bash", "-xeuo", "pipefail", "-O", "globstar", "-O", "dotglob", "-c"]

ARG RUBY_MAJOR_VERSION
ARG UBUNTU_SNAPSHOT
ENV DEBIAN_FRONTEND="noninteractive"
ENV LANG=C.UTF-8
ENV GEM_HOME=/home/danbooru/bundle
ENV GEM_PATH=/home/danbooru/bundle/ruby/${RUBY_MAJOR_VERSION}.0:/usr/local/lib/ruby/gems/${RUBY_MAJOR_VERSION}.0
ENV PATH=$GEM_HOME/bin:$PATH

# Makes useradd and passwd record SOURCE_DATE_EPOCH as the password change date in /etc/shadow, not the current date.
ARG SOURCE_DATE_EPOCH
RUN <<EOS
  userdel ubuntu
  useradd --user-group danbooru --create-home --shell /bin/bash

  cat > /etc/apt/apt.conf.d/local <<EOF
    Dpkg::Options {
      "--force-confnew";
      "--force-confdef";
      "--log=/dev/null";
    }

    Dir::Log::History "/dev/null";
    Dir::Log::Terminal "/dev/null";

    # Handle snapshot.ubuntu.com timeouts more gracefully
    Acquire::Retries "5";

    # Record the hash of every .deb installed, for docker/apt-lock (see the apt-lock stage).
    DPkg::Pre-Install-Pkgs { "xargs -r sha256sum | sed 's| /var/cache/apt/archives/| |' >> /var/lib/apt/installed.sha256"; };
EOF

  # The snapshot server needs HTTPS, so install ca-certificates first. Install it from the release pocket only, which
  # never changes, instead of resolute-updates, which would install newer packages than the snapshot has.
  grep -v '^#' /etc/apt/sources.list.d/ubuntu.sources | awk -v RS= 'NR == 1' | sed -e "s/^Suites: .*/Suites: $(. /etc/os-release && echo $VERSION_CODENAME)/" -e 's/^Components: .*/Components: main/' > /tmp/release.sources
  apt-get install --update -y --no-install-recommends -o Dir::Etc::SourceParts=/nonexistent -o Dir::Etc::SourceList=/tmp/release.sources ca-certificates
  rm /tmp/release.sources

  cat > /etc/apt/apt.conf.d/50snapshot <<EOF
    APT::Snapshot "$UBUNTU_SNAPSHOT";
    Acquire::Snapshots::URI::Host::ports.ubuntu.com "https://snapshot.ubuntu.com/ubuntu/@SNAPSHOTID@/";
EOF

  rm -rf /var/lib/apt/lists/*
  apt-get update
  apt-get upgrade -y

  # libheif-plugin-libde265 (HEIC) is left out on purpose. We only accept AVIF, and libde265 has a history of security bugs.
  apt-get install -y --no-install-recommends \
    postgresql-client mkvtoolnix rclone openssl perl perl-modules-5.40 libpq5 libpcre2-8-0 libsodium23 \
    libgmpxx4ldbl zlib1g libfftw3-bin libwebp7 libwebpmux3 libwebpdemux2 liborc-0.4-0t64 liblcms2-2 libpng16-16t64 libexpat1 \
    libglib2.0-0t64 libgif7 libexif12 libheif1 libheif-plugin-dav1d libx264-165 libx265-215 libsvtav1enc2 \
    libvpx12 libdav1d7 libseccomp-dev libjemalloc2 libarchive13t64 libyaml-0-2 libffi8 \
    libreadline8t64 libarchive-zip-perl tini busybox less ncdu curl

  apt-get purge -y --allow-remove-essential pkg-config e2fsprogs mount procps python3 tzdata
  apt-get autoremove -y
  # Keep /var/lib/dpkg, so that apt-get install in later stages doesn't reinstall packages that are already installed.
  rm -rf /etc/gnutls/config /var/lib/apt/lists/* /var/lib/dpkg/*-old /var/{cache,log} /usr/share/{doc,info}/* /usr/local/*
  mkdir -p /var/{cache,log}/apt
  ln -sf /dev/null /var/log/alternatives.log

  busybox --install -s
EOS



# The base layer for building dependencies. All builds take place inside /build.
FROM base AS build-base
WORKDIR /build

RUN <<EOS
  apt-get update
  apt-get install -y --no-install-recommends ca-certificates g++ make pkg-config git
EOS



# Build Ruby. Output is in /usr/local.
FROM build-base AS build-ruby
ARG RUBY_BUILD_DEPS="rustc libssl-dev libgmp-dev libyaml-dev libffi-dev libreadline-dev zlib1g-dev"
ARG GEMS_BUILD_DEPS="libpq-dev ragel"
RUN apt-get install -y --no-install-recommends $RUBY_BUILD_DEPS $GEMS_BUILD_DEPS

# Defaults to the number of CPUs. Setting it means not using CI's build cache.
ARG JOBS
ARG RUBY_VERSION
ARG RUBY_MAJOR_VERSION
ARG RUBY_SHA256
ARG SOURCE_DATE_EPOCH
RUN <<EOS
  curl -fsSL -o ruby.tar.gz "https://cache.ruby-lang.org/pub/ruby/${RUBY_MAJOR_VERSION}/ruby-${RUBY_VERSION}.tar.gz"
  echo "${RUBY_SHA256}  ruby.tar.gz" | sha256sum -c
  tar --strip-components=1 -xzvf ruby.tar.gz

  ./configure --enable-yjit --enable-shared --disable-install-doc
  make -j"${JOBS:-$(nproc)}" install

  find /usr/local -type f -executable -exec strip --strip-unneeded {} \;
  find /usr/local -name mkmf.log -delete
  rm -rf *

  # Clamp mtimes for Bootsnap (see build-bootsnap).
  if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then
    find /usr/local/lib/ruby -newermt "@$SOURCE_DATE_EPOCH" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
  fi

  ruby --version
EOS



# Build MozJPEG. Output is in /usr/local.
# TODO: remove -DCMAKE_POLICY_VERSION_MINIMUM=3.5 once MozJPEG is updated
FROM build-base AS build-mozjpeg
ARG MOZJPEG_BUILD_DEPS="cmake nasm libpng-dev zlib1g-dev"
ARG VIPS_BUILD_DEPS="meson libgirepository1.0-dev libfftw3-dev libwebp-dev liborc-dev liblcms2-dev libpng-dev libexpat1-dev libglib2.0-dev libgif-dev libexif-dev libheif-dev"
RUN apt-get install -y --no-install-recommends $MOZJPEG_BUILD_DEPS $VIPS_BUILD_DEPS

ARG JOBS
ARG MOZJPEG_VERSION
ARG MOZJPEG_SHA256
RUN <<EOS
  curl -fsSL -o mozjpeg.tar.gz "https://github.com/mozilla/mozjpeg/archive/refs/tags/v${MOZJPEG_VERSION}.tar.gz"
  echo "${MOZJPEG_SHA256}  mozjpeg.tar.gz" | sha256sum -c
  tar --strip-components=1 -xzvf mozjpeg.tar.gz

  cmake -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_INSTALL_PREFIX=/usr/local -DENABLE_STATIC=0 -DWITH_ARITH_ENC=1 -DWITH_ARITH_DEC=1 .
  make -j"${JOBS:-$(nproc)}" install/strip

  rm -rf * /usr/local/share /usr/local/man

  cjpeg -version
EOS



# Build libvips. Output is in /usr/local.
FROM build-mozjpeg AS build-vips
ARG VIPS_VERSION
ARG VIPS_SHA256
RUN <<EOS
  curl -fsSL -o vips.tar.xz "https://github.com/libvips/libvips/releases/download/${VIPS_VERSION}/vips-${VIPS_VERSION#v}.tar.xz"
  echo "${VIPS_SHA256}  vips.tar.xz" | sha256sum -c
  tar --strip-components=1 -xJvf vips.tar.xz

  meson setup build --prefix /usr/local --buildtype release --strip -Dcplusplus=false
  meson compile -C build
  meson install -C build

  rm -rf * /usr/local/share /usr/local/man

  ldconfig
  vips --version
EOS



# Build FFmpeg. Output is in /usr/local.
FROM build-base AS build-ffmpeg
ARG FFMPEG_BUILD_DEPS="nasm libx264-dev libx265-dev libsvtav1enc-dev libvpx-dev libdav1d-dev zlib1g-dev"
RUN apt-get install -y --no-install-recommends $FFMPEG_BUILD_DEPS

ARG JOBS
ARG FFMPEG_VERSION
ARG FFMPEG_SHA256
ARG FFMPEG_BUILD_OPTIONS="\
  --disable-ffplay --disable-network --disable-doc --disable-static --enable-shared --enable-gpl \
  --enable-libx264 --enable-libx265 --enable-libsvtav1 --enable-libvpx --enable-libdav1d --enable-zlib \
  --disable-muxers \
    --enable-muxer=mp4 --enable-muxer=webm --enable-muxer=matroska --enable-muxer=image2 --enable-muxer=null \
  --disable-demuxers \
    --enable-demuxer=mov,mp4,m4a,3gp,3g2,mj2 --enable-demuxer=matroska,webm --enable-demuxer=image2 \
    --enable-demuxer=apng --enable-demuxer=gif --enable-demuxer=concat \
  --disable-filters \
    --enable-filter=scale --enable-filter=thumbnail --enable-filter=silencedetect --enable-filter=ebur128 \
    --enable-filter=aresample --enable-filter=anull --enable-filter=null --enable-filter=copy \
    --enable-filter=pad --enable-filter=fillborders \
  --disable-encoders \
    --enable-encoder=libvpx_vp8 --enable-encoder=libvpx_vp9 --enable-encoder=libx264 --enable-encoder=libx265 --enable-encoder=libsvtav1 \
    --enable-encoder=png --enable-encoder=null --enable-encoder=wrapped_avframe --enable-encoder=pcm_s16le \
  --disable-decoders \
    --enable-decoder=vp8 --enable-decoder=vp9 --enable-decoder=h264 --enable-decoder=hevc --enable-decoder=libdav1d \
    --enable-decoder=mpeg4 --enable-decoder=mjpeg --enable-decoder=png --enable-decoder=apng --enable-decoder=gif \
    --enable-decoder=webp --enable-decoder=aac --enable-decoder=mp3 --enable-decoder=mp2 --enable-decoder=opus \
    --enable-decoder=vorbis --enable-decoder=ac3 \
  --disable-protocols \
    --enable-protocol=file \
  --disable-bsfs \
"

RUN <<EOS
  curl -fsSL -o ffmpeg.tar.gz "https://github.com/FFmpeg/FFmpeg/archive/refs/tags/n${FFMPEG_VERSION}.tar.gz"
  echo "${FFMPEG_SHA256}  ffmpeg.tar.gz" | sha256sum -c
  tar --strip-components=1 -xzvf ffmpeg.tar.gz

  ./configure $FFMPEG_BUILD_OPTIONS
  make -j"${JOBS:-$(nproc)}" install

  rm -rf * /usr/local/include /usr/local/share

  ldconfig
  ffmpeg -version
  ffprobe -version
EOS



# Build ExifTool. Output is in /usr/local.
FROM build-base AS build-exiftool
ARG EXIFTOOL_BUILD_DEPS="perl perl-modules-5.40 libarchive-zip-perl"
RUN apt-get install -y --no-install-recommends $EXIFTOOL_BUILD_DEPS

ARG JOBS
ARG EXIFTOOL_VERSION
ARG EXIFTOOL_SHA256
RUN <<EOS
  curl -fsSL -o exiftool.tar.gz "https://github.com/exiftool/exiftool/archive/refs/tags/${EXIFTOOL_VERSION}.tar.gz"
  echo "${EXIFTOOL_SHA256}  exiftool.tar.gz" | sha256sum -c
  tar --strip-components=1 -xzvf exiftool.tar.gz

  perl Makefile.PL
  make -j"${JOBS:-$(nproc)}" install

  rm -rf * /usr/local/man /usr/local/share/**/*.pod /usr/local/lib/**/perllocal.pod

  exiftool -ver
  perl -e 'require Compress::Zlib'
  perl -e 'require Archive::Zip'
  perl -e 'require Digest::MD5'
EOS



# Build OpenResty. Output is in /usr/local.
FROM build-base AS build-openresty
ARG OPENRESTY_BUILD_DEPS="libssl-dev libpcre2-dev zlib1g-dev"
RUN apt-get install -y --no-install-recommends $OPENRESTY_BUILD_DEPS

ARG JOBS
ARG OPENRESTY_VERSION
ARG OPENRESTY_SHA256
ARG OPENRESTY_BUILD_OPTIONS="\
 --with-threads --with-compat --with-pcre-jit --with-file-aio \
 --with-http_gunzip_module --with-http_gzip_static_module \
 --with-http_realip_module --with-http_ssl_module \
 --with-http_stub_status_module --with-http_v2_module \
"

RUN <<EOS
  curl -fsSL -o openresty.tar.gz "https://github.com/openresty/openresty/releases/download/${OPENRESTY_VERSION}/openresty-${OPENRESTY_VERSION#v}.tar.gz"
  echo "${OPENRESTY_SHA256}  openresty.tar.gz" | sha256sum -c
  tar --strip-components=1 -xzvf openresty.tar.gz

  ./configure -j"${JOBS:-$(nproc)}" --prefix=/usr/local $OPENRESTY_BUILD_OPTIONS
  make -j"${JOBS:-$(nproc)}" install

  find /usr/local -type f -executable -exec strip --strip-unneeded {} \;
  rm -rf * /usr/local/{site,pod,COPYRIGHT}

  openresty -version
EOS



# Install NodeJS. Output is in /usr/local.
FROM build-base AS build-node
RUN apt-get install -y --no-install-recommends xz-utils

ARG NODE_VERSION
ARG NODE_SHA256_AMD64
ARG NODE_SHA256_ARM64
ARG TARGETARCH
RUN <<EOS
  case "$TARGETARCH" in
    amd64) NODE_ARCH="x64" NODE_SHA256="$NODE_SHA256_AMD64" ;;
    arm64) NODE_ARCH="arm64" NODE_SHA256="$NODE_SHA256_ARM64" ;;
    *) echo "Unsupported architecture: $TARGETARCH" >&2; exit 1 ;;
  esac

  curl -fsSL -o node.tar.xz "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${NODE_ARCH}.tar.xz"
  echo "${NODE_SHA256}  node.tar.xz" | sha256sum -c
  tar --strip-components=1 -xJvf node.tar.xz

  cp -rdv ./bin /usr/local
  cp -rdv ./lib /usr/local
  find /usr/local -type f -executable -exec strip --strip-unneeded {} \;
  rm -rf ./*

  node --version
  npm --version
EOS



# Build Ruby gems. Output is in /home/danbooru/bundle.
FROM build-ruby AS build-gems
WORKDIR /danbooru

COPY --chown=danbooru:danbooru --chmod=u=rwX,go=rX lib/dtext_rb/ lib/dtext_rb/
USER danbooru

RUN <<EOS
  cd lib/dtext_rb
  bin/install
EOS

COPY --link --chmod=u=rwX,go=rX Gemfile Gemfile.lock ./

ARG JOBS
ARG SOURCE_DATE_EPOCH
RUN <<EOS
  BUNDLE_FROZEN=1 bundle install --no-cache --jobs "${JOBS:-$(nproc)}"

  # bundle install --jobs has a race condition in how it sets the umask that can leave random directories world-writable.
  chmod -R go-w $GEM_HOME

  cd $GEM_HOME
  find . -regextype egrep -regex '.*\.(o|a|c|h|hh|hpp|exe|java|md|po|log|out|gem|rdoc)$' -delete
  find . -regextype egrep -regex '^.*/(Change|CHANGE|NEWS|LICENSE|COPYING|LEGAL|AUTHORS|CONTRIBUTORS|THANK|README|INSTALL|NOTICE|TODO|.github).*$' -delete
  find . -type f -executable -exec strip --strip-unneeded {} \;

  rm -rf gems/rbtrace-*/ext/src

  # Delete native extensions precompiled for other Ruby versions, e.g. gems/pg-1.7.0-x86_64-linux/lib/3.4/ when lib/4.0/ exists.
  ruby -rfileutils -e '
    version = RUBY_VERSION[/\A\d+\.\d+/]
    Dir.glob("gems/*/lib{,/*}/#{version}").each do |dir|
      FileUtils.rm_rf(Dir.glob("#{File.dirname(dir)}/[0-9].[0-9]") - [dir])
    end
  '

  # Clamp mtimes for Bootsnap (see build-bootsnap).
  if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then
    find $GEM_HOME -newermt "@$SOURCE_DATE_EPOCH" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
  fi
EOS



# Build Javascript and CSS assets. Output is in /danbooru/public/packs and /danbooru/node_modules.
FROM build-node AS build-assets
WORKDIR /danbooru

COPY --link --chmod=u=rwX,go=rX package.json package-lock.json ./

RUN <<EOS
  mkdir -p node_modules public/packs public/packs-dev
  chown danbooru:danbooru /danbooru node_modules public/packs public/packs-dev
EOS

USER danbooru
RUN npm ci

COPY --link --chmod=u=rwX,go=rX postcss.config.js babel.config.json ./
COPY --link --chmod=u=rwX,go=rX config/shakapacker.yml ./config/
COPY --link --chmod=u=rwX,go=rX config/webpack/ ./config/webpack/
COPY --link --chmod=u=rwX,go=rX public/images ./public/images
COPY --link --chmod=u=rwX,go=rX public/logos ./public/logos
COPY --link --chmod=u=rwX,go=rX public/fonts ./public/fonts
COPY --link --chmod=u=rwX,go=rX --exclude=**/*.rb --exclude=**/*.erb app/components/ ./app/components
COPY --link --chmod=u=rwX,go=rX app/javascript/ ./app/javascript

ARG SOURCE_DATE_EPOCH
RUN <<EOS
  RAILS_ENV=production NODE_ENV=production npx webpack --mode production -c config/webpack/webpack.config.js

  # Clamp mtimes so that build-bootsnap doesn't copy the assets into a new layer.
  if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then
    find public/packs -newermt "@$SOURCE_DATE_EPOCH" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
  fi
EOS



# The settings shared by the production and development layers. Contains no build outputs, so that the layers built on
# top of it stay cached until the base layer changes.
FROM base AS runtime-base
WORKDIR /danbooru

# http://jemalloc.net/jemalloc.3.html#tuning
ENV LD_PRELOAD=libjemalloc.so.2
ENV MALLOC_CONF=background_thread:true,narenas:2,dirty_decay_ms:1000,muzzy_decay_ms:0,tcache:false

# https://github.com/ruby/ruby/blob/master/doc/yjit/yjit.md
ENV RUBY_YJIT_ENABLE=1

# https://github.com/shopify/bootsnap#environment-variables
ENV BOOTSNAP_CACHE_DIR=/home/danbooru/bootsnap
ENV BOOTSNAP_READONLY=true

ENV DOCKER=true

RUN <<EOS
  mkdir -p /images
  chown danbooru:danbooru /images
EOS

ENTRYPOINT ["tini", "-g", "--"]
CMD ["bin/rails", "server"]



# The base layer for the production layer. Contains everything but the /danbooru directory.
FROM runtime-base AS danbooru-base

COPY --link --from=build-ffmpeg /usr/local /usr/local
COPY --link --from=build-exiftool /usr/local /usr/local
COPY --link --from=build-openresty /usr/local /usr/local
COPY --link --from=build-vips /usr/local /usr/local
COPY --link --from=build-ruby /usr/local /usr/local
COPY --link --from=build-gems $GEM_HOME $GEM_HOME
COPY --link --from=build-assets /danbooru/public/packs /danbooru/public/packs

RUN <<EOS
  ldconfig
  rm /var/cache/ldconfig/aux-cache
  chown danbooru:danbooru /danbooru /home/danbooru public/packs $GEM_HOME
EOS



# The /danbooru directory on top of the base Danbooru layer.
FROM danbooru-base AS danbooru-app
USER danbooru

COPY --chown=danbooru:danbooru --chmod=u=rwX,go=rX . /danbooru

RUN <<EOS
  mkdir -p public/data public/packs-dev
  ln -s packs public/packs-test
  ln -s /tmp tmp
EOS



# Fill the Bootsnap cache by booting the app, so it only contains files that are actually loaded. The development
# image reuses this cache, so boot the development and test environments too.
#
# The cache records the mtime of each file, so first clamp mtimes to SOURCE_DATE_EPOCH, like `rewrite-timestamp`
# does when the image is exported. Otherwise the cache would record build times, and would be stale in the image.
#
# Touching files copies them into a new layer, and this stage is rebuilt on every commit, so Ruby, the gems, and the
# assets are already clamped in the stages that build them, and are only touched here if they're still newer. That
# happens when a `COPY --from` reuses a layer cached from an earlier build, because its cache key ignores mtimes.
FROM danbooru-app AS build-bootsnap
ARG SOURCE_DATE_EPOCH
USER root

RUN <<EOS
  if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then
    find /danbooru $GEM_HOME /usr/local/lib/ruby -newermt "@$SOURCE_DATE_EPOCH" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
  fi
EOS

USER danbooru
RUN <<EOS
  BOOTSNAP_READONLY=false bin/rails runner -e development 'Rails.application.eager_load!'
  BOOTSNAP_READONLY=false bin/rails runner -e test 'Rails.application.eager_load!'
  BOOTSNAP_READONLY=false bin/rails runner -e production 'Rails.application.eager_load!'

  # The load path cache lists each directory's files in the order the filesystem returns them, which depends on
  # whether the layer was built here or unpacked from the build cache. Sort the lists, so that the cache is the same.
  # The order doesn't matter to Bootsnap. The cache is a hash of `{ "/path" => [mtime, ["file.rb", ...]] }`.
  ruby -rmsgpack -e '
    path = "#{ENV.fetch("BOOTSNAP_CACHE_DIR")}/bootsnap/load-path-cache"
    cache = MessagePack.load(File.binread(path)).to_h { |dir, (mtime, files)| [dir, files ? [mtime, files.sort] : mtime] }
    File.binwrite(path, MessagePack.dump(cache))
  '
EOS

# Test that everything works. This is done here instead of in the production stage because Bootsnap rewrites a few
# cache entries during boot even in readonly mode, which would record the unclamped mtimes in the production image.
RUN <<EOS
  vips --version
  ruby --version
  cjpeg -version
  ffmpeg -version
  ffprobe -version
  exiftool -ver
  openresty -version
  bin/good_job --help > /dev/null
  bin/rails runner -e production 'puts "#{Danbooru.config.app_name}/#{Rails.application.config.x.git_hash}"'
EOS



# The production layer. Contains the final /danbooru directory and the Bootsnap cache.
FROM danbooru-app AS production

COPY --link --chown=1000:1000 --from=build-bootsnap /home/danbooru/bootsnap /home/danbooru/bootsnap

ARG DOCKER_IMAGE_REVISION=""
ARG DOCKER_IMAGE_COMMIT_DATE=""
ENV DOCKER_IMAGE_REVISION=$DOCKER_IMAGE_REVISION
ENV DOCKER_IMAGE_COMMIT_DATE=$DOCKER_IMAGE_COMMIT_DATE



# The development packages. This is built on top of runtime-base instead of danbooru-base so that it isn't rebuilt
# on every commit. Anything built on top of the build outputs gets rebuilt whenever they change, and in CI, steps
# after a run of `COPY --link` layers can miss the registry cache even when nothing changed.
FROM runtime-base AS development-base

# For passwd -d (see base).
ARG SOURCE_DATE_EPOCH
RUN <<EOS
  apt-get update
  apt-get install -y --no-install-recommends g++ make ragel git sudo gpg socat libyaml-dev libpq-dev ripgrep openssh-client strace gdb \
    dropbear-bin openssh-sftp-server # for the SFTP tests in test/unit/storage_manager_test.rb
  rm -rf /var/lib/apt/lists/* /var/cache/apt/* /var/cache/ldconfig/aux-cache

  groupadd admin -U danbooru
  passwd -d danbooru

  touch /home/danbooru/.sudo_as_admin_successful
  chown danbooru:danbooru /danbooru /home/danbooru/.sudo_as_admin_successful
EOS

# Install the GitHub CLI from GitHub, because the version in the Ubuntu snapshot is too old.
ARG GH_VERSION
ARG GH_SHA256_AMD64
ARG GH_SHA256_ARM64
ARG TARGETARCH
RUN <<EOS
  case "$TARGETARCH" in
    amd64) GH_SHA256="$GH_SHA256_AMD64" ;;
    arm64) GH_SHA256="$GH_SHA256_ARM64" ;;
    *) echo "Unsupported architecture: $TARGETARCH" >&2; exit 1 ;;
  esac

  curl -fsSL -o /tmp/gh.tar.gz "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_${TARGETARCH}.tar.gz"
  echo "${GH_SHA256}  /tmp/gh.tar.gz" | sha256sum -c
  tar -xzf /tmp/gh.tar.gz --strip-components=1 -C /usr/local "gh_${GH_VERSION}_linux_${TARGETARCH}/bin/gh"
  rm /tmp/gh.tar.gz

  gh --version
EOS



# The development layer. Contains the production layer, plus enables passwordless sudo, includes nodejs and node_modules
# for building JS/CSS files, and includes tools and libraries needed for building certain Ruby gems.
FROM development-base AS development

COPY --link --from=danbooru-base /etc/ld.so.cache /etc/ld.so.cache
COPY --link --from=danbooru-base /usr/local /usr/local
COPY --link --chown=1000:1000 --from=danbooru-base $GEM_HOME $GEM_HOME
COPY --link --from=build-node /usr/local /usr/local
COPY --link --chown=1000:1000 --from=build-assets /danbooru/node_modules /node_modules
COPY --link --chown=1000:1000 --from=production /home/danbooru/bootsnap /home/danbooru/bootsnap
COPY --link --chown=1000:1000 --from=production /danbooru /danbooru

ARG DOCKER_IMAGE_REVISION=""
ARG DOCKER_IMAGE_COMMIT_DATE=""
ENV DOCKER_IMAGE_REVISION=$DOCKER_IMAGE_REVISION
ENV DOCKER_IMAGE_COMMIT_DATE=$DOCKER_IMAGE_COMMIT_DATE

ARG RUBY_VERSION
ARG RUBY_MAJOR_VERSION
ARG MOZJPEG_VERSION
ARG VIPS_VERSION
ARG FFMPEG_VERSION
ARG EXIFTOOL_VERSION
ARG OPENRESTY_VERSION
ARG NODE_VERSION
ARG UBUNTU_VERSION

ENV RUBY_VERSION=$RUBY_VERSION
ENV RUBY_MAJOR_VERSION=$RUBY_MAJOR_VERSION
ENV MOZJPEG_VERSION=$MOZJPEG_VERSION
ENV VIPS_VERSION=$VIPS_VERSION
ENV FFMPEG_VERSION=$FFMPEG_VERSION
ENV EXIFTOOL_VERSION=$EXIFTOOL_VERSION
ENV OPENRESTY_VERSION=$OPENRESTY_VERSION
ENV NODE_VERSION=$NODE_VERSION
ENV UBUNTU_VERSION=$UBUNTU_VERSION

USER danbooru



# The apt lockfile: the hash of every .deb that any stage installed, in sha256sum format. It isn't used by the build,
# it only records what was installed. bin/build-docker-image writes it to docker/apt-lock/.
FROM base AS apt-lock-collect
COPY --from=build-gems /var/lib/apt/installed.sha256 /installed/build-gems
COPY --from=build-vips /var/lib/apt/installed.sha256 /installed/build-vips
COPY --from=build-ffmpeg /var/lib/apt/installed.sha256 /installed/build-ffmpeg
COPY --from=build-exiftool /var/lib/apt/installed.sha256 /installed/build-exiftool
COPY --from=build-openresty /var/lib/apt/installed.sha256 /installed/build-openresty
COPY --from=build-node /var/lib/apt/installed.sha256 /installed/build-node
COPY --from=development-base /var/lib/apt/installed.sha256 /installed/development-base
RUN sort -k2 -u /installed/* > /$(dpkg --print-architecture).lock

FROM scratch AS apt-lock
COPY --from=apt-lock-collect /*.lock /
