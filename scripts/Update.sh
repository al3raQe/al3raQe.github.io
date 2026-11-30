#!/bin/bash

BASE_DIR="./debs"
OUTPUT_FILE="Packages"
ARCHS=("arm" "arm64" "arm64e")

for ARCH in "${ARCHS[@]}"; do
    mkdir -p "$BASE_DIR/$ARCH"
done

for deb in "$BASE_DIR"/*.deb; do
    [ -e "$deb" ] || continue

    dpkg-deb -x "$deb" temp_dir
    dpkg-deb -e "$deb" temp_dir/DEBIAN

    sed -i \
      -e '/^Recommended:/d' \
      -e 's/+debug//' \
      temp_dir/DEBIAN/control

    dpkg-deb --build temp_dir "$deb"
    rm -rf temp_dir

    package=$(dpkg-deb -f "$deb" Package | tr -d '[:space:]')
    version=$(dpkg-deb -f "$deb" Version | tr -d '[:space:]')
    arch=$(dpkg-deb -f "$deb" Architecture | sed 's/^iphoneos-//' | tr -d '[:space:]')
    new_name="${package}.${version}.${arch}.deb"
    new_path="$BASE_DIR/$arch/$new_name"
    ARCH_DIR="$BASE_DIR/$arch"
    mkdir -p "$ARCH_DIR"

    # Replace any existing version of this package for the same architecture.
    for existing_deb in "$ARCH_DIR"/*.deb; do
        [ -e "$existing_deb" ] || continue

        existing_package=$(dpkg-deb -f "$existing_deb" Package | tr -d '[:space:]')
        existing_version=$(dpkg-deb -f "$existing_deb" Version | tr -d '[:space:]')
        existing_arch=$(dpkg-deb -f "$existing_deb" Architecture | sed 's/^iphoneos-//' | tr -d '[:space:]')

        if [ "$existing_package" = "$package" ] && [ "$existing_version" = "$version" ] && [ "$existing_arch" = "$arch" ]; then
            rm -f -- "$existing_deb"
        fi
    done

    mv "$deb" "$new_path"
done

# Rename and move packages to the directory matching their Architecture field.
for ARCH in "${ARCHS[@]}"; do
    ARCH_DIR="$BASE_DIR/$ARCH"

    for deb in "$ARCH_DIR"/*.deb; do
        [ -e "$deb" ] || continue

        package=$(dpkg-deb -f "$deb" Package | tr -d '[:space:]')
        version=$(dpkg-deb -f "$deb" Version | tr -d '[:space:]')
        arch=$(dpkg-deb -f "$deb" Architecture | sed 's/^iphoneos-//' | tr -d '[:space:]')

        case " ${ARCHS[*]} " in
            *" $arch "*) ;;
            *)
                echo "Skipping unsupported architecture '$arch': $deb"
                continue
                ;;
        esac

        new_name="${package}.${version}.${arch}.deb"
        target_dir="$BASE_DIR/$arch"
        new_path="$target_dir/$new_name"

        if [ "$deb" != "$new_path" ] && [ ! -e "$new_path" ]; then
            mv "$deb" "$new_path"
        fi
    done
done

> "$OUTPUT_FILE"
for ARCH in "${ARCHS[@]}"; do
    ARCH_DIR="$BASE_DIR/$ARCH"
    [ -d "$ARCH_DIR" ] && apt-ftparchive packages "$ARCH_DIR" >> "$OUTPUT_FILE"
done

PACKAGES_FILE="./Packages"
TEMP_FILE="./Packages_temp"
DEFAULT_ICON="Icon: https://al3raqe.github.io/photo/al3raQe.png"

if [ ! -f "$PACKAGES_FILE" ]; then
    echo "Error: Packages file not found."
    exit 1
fi

awk -v default_icon="$DEFAULT_ICON" '
BEGIN { RS=""; FS="\n" }
{
    has_icon = 0
    new_package = ""

    for (i=1; i<=NF; i++) {
        if ($i ~ /^Icon:/) {
            has_icon = 1
        }
        new_package = new_package $i "\n"
    }

    if (!has_icon) {
        new_package = new_package default_icon "\n"
    }

    print new_package
}
' "$PACKAGES_FILE" > "$TEMP_FILE"

mv "$TEMP_FILE" "$PACKAGES_FILE"

echo "Icons added where missing ✅"

bzip2 -c Packages > Packages.bz2
gzip -c Packages > Packages.gz
xz -c Packages > Packages.xz
zstd -c Packages > Packages.zst

git add --all
git commit -m "Update"
git push
