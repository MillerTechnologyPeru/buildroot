################################################################################
#
# icu
#
################################################################################

ICU_VERSION = 78.2
ICU_SOURCE = icu4c-$(ICU_VERSION)-sources.tgz
ICU_SITE = \
	https://github.com/unicode-org/icu/releases/download/release-$(ICU_VERSION)
ICU_LICENSE = ICU License
ICU_LICENSE_FILES = LICENSE
ICU_CPE_ID_VENDOR = unicode
ICU_CPE_ID_PRODUCT = international_components_for_unicode

ICU_DEPENDENCIES = host-icu
ICU_INSTALL_STAGING = YES
ICU_CONFIG_SCRIPTS = icu-config
ICU_CONF_OPTS = \
	--with-cross-build=$(HOST_ICU_DIR)/source \
	--disable-samples \
	--disable-tests

# the icu build process breaks if the TARGET environment variable is
# non-empty
ICU_CONF_ENV += TARGET=""
ICU_MAKE_ENV += TARGET=""
HOST_ICU_CONF_ENV += TARGET=""
HOST_ICU_MAKE_ENV += TARGET=""

# When available, icu prefers to use C++11 atomics, which rely on the
# __atomic builtins. On certain architectures, this requires linking
# with libatomic starting from gcc 4.8.
ifeq ($(BR2_TOOLCHAIN_HAS_LIBATOMIC),y)
ICU_CONF_ENV += LIBS="-latomic"
endif

# strtod_l() is not supported by musl; also xlocale.h is missing
ifeq ($(BR2_TOOLCHAIN_USES_MUSL),y)
ICU_CONF_ENV += ac_cv_func_strtod_l=no
endif

HOST_ICU_CONF_OPTS = \
	--disable-samples \
	--disable-tests \
	--disable-extras \
	--disable-icuio \
	--disable-layout
ICU_SUBDIR = source
HOST_ICU_SUBDIR = source

# ICU build scripting adds paths to LD_LIBRARY_PATH using
#   LD_LIBRARY_PATH="custom-path:${LD_LIBRARY_PATH}"
# which, if LD_LIBRARY_PATH was empty, causes the last search directory
# to be the working directory, causing the build to try to load target
# libraries, possibly crashing the build due to ABI mismatches.
# Workaround by ensuring LD_LIBRARY_PATH is never empty.
# https://unicode-org.atlassian.net/browse/ICU-21417
ifeq ($(LD_LIBRARY_PATH),)
ICU_MAKE_ENV += LD_LIBRARY_PATH=/dev/null
endif

ICU_CUSTOM_DATA_PATH = $(call qstrip,$(BR2_PACKAGE_ICU_CUSTOM_DATA_PATH))

ifneq ($(ICU_CUSTOM_DATA_PATH),)
define ICU_COPY_CUSTOM_DATA
	cp $(ICU_CUSTOM_DATA_PATH) $(@D)/source/data/in/
endef
ICU_POST_PATCH_HOOKS += ICU_COPY_CUSTOM_DATA
endif

# For a big-endian target built on a little-endian machine, the data can't
# go into libicudata: pkgdata packages it on the build machine, in that
# machine's byte order around items already swapped to the target's, and
# genccode emits the package as .long words read in that order. libicudata
# then holds a package ICU can't read, and every locale comes back empty.
# Install the data archive instead, in /usr/share/icu/<version>, where ICU
# looks for it, swapped whole to big-endian by host-icu's icupkg.
ifeq ($(BR2_ENDIAN),"BIG")
ICU_CONF_OPTS += --with-data-packaging=archive
ICU_REMOVE_DATA = find $(TARGET_DIR)/usr/share/icu -type f ! -name 'icudt*.dat' -delete
define ICU_SWAP_DATA_ARCHIVE
	mkdir -p $(@D)/swapped
	for archive in $(TARGET_DIR)/usr/share/icu/$(ICU_VERSION)/icudt*b.dat; do \
		$(HOST_DIR)/sbin/icupkg -tb $$archive $(@D)/swapped/$$(basename $$archive) && \
		mv $(@D)/swapped/$$(basename $$archive) $$archive || exit 1; \
	done
endef
ICU_POST_INSTALL_TARGET_HOOKS += ICU_SWAP_DATA_ARCHIVE
else
ICU_REMOVE_DATA = rm -rf $(TARGET_DIR)/usr/share/icu
endif

define ICU_REMOVE_DEV_FILES
	rm -f $(addprefix $(TARGET_DIR)/usr/bin/,derb genbrk gencfu gencnval gendict genrb icuinfo makeconv uconv)
	rm -f $(addprefix $(TARGET_DIR)/usr/sbin/,genccode gencmn gennorm2 gensprep icupkg)
	$(ICU_REMOVE_DATA)
endef
ICU_POST_INSTALL_TARGET_HOOKS += ICU_REMOVE_DEV_FILES

$(eval $(autotools-package))
$(eval $(host-autotools-package))
