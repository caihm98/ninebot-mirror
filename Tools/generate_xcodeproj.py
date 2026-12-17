#!/usr/bin/env python3
# Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
# SPDX-License-Identifier: GPL-3.0-only
# Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).
"""Generates a clean, self-contained NinebotDash.xcodeproj for iOS 16.0+.

Targets:
  * NinebotDash           - original virtual-dashboard casting app
  * NinebotMirror         - standalone phone-screen mirroring app (own credential UI)
  * NinebotMirrorBroadcast- ReplayKit broadcast upload extension embedded in NinebotMirror
"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJ_DIR = os.path.join(ROOT, "NinebotDash.xcodeproj")
SCHEME_DIR = os.path.join(PROJ_DIR, "xcshareddata", "xcschemes")
os.makedirs(SCHEME_DIR, exist_ok=True)


def uid(name: str) -> str:
    return hashlib.sha1(f"NinebotDash::{name}".encode()).hexdigest()[:24].upper()


def collect_swift_sources(rel_root: str) -> list[str]:
    base = os.path.join(ROOT, rel_root)
    out = []
    for dirpath, _, filenames in os.walk(base):
        for f in filenames:
            if f.endswith(".swift"):
                full = os.path.join(dirpath, f)
                rel = os.path.relpath(full, ROOT).replace(os.sep, "/")
                out.append(rel)
    return sorted(out)


def collect_resource_files(rel_root: str) -> list[str]:
    base = os.path.join(ROOT, rel_root)
    if not os.path.isdir(base):
        return []
    out = []
    for dirpath, _, filenames in os.walk(base):
        for f in filenames:
            if f.lower().endswith((".png", ".jpg", ".jpeg", ".webp", ".ttf", ".otf")):
                full = os.path.join(dirpath, f)
                rel = os.path.relpath(full, ROOT).replace(os.sep, "/")
                out.append(rel)
    return sorted(out)


def collect_legal_files() -> list[str]:
    out = []
    for name in ("LICENSE", "NOTICE"):
        if os.path.isfile(os.path.join(ROOT, name)):
            out.append(name)
    return out


core_files = collect_swift_sources("Sources/NinebotDashCore")
core_resources = collect_resource_files("Sources/NinebotDashCore/Resources")
legal_files = collect_legal_files()
ios_files = collect_swift_sources("iOSApp")
standalone_files = collect_swift_sources("StandaloneMirrorApp")
mirror_localized_resources = [
    p for p in ["StandaloneMirrorApp/en.lproj/Localizable.strings"]
    if os.path.isfile(os.path.join(ROOT, p))
]
broadcast_files = collect_swift_sources("BroadcastExtension")

ios_set = set(ios_files)
core_set = set(core_files)
standalone_set = set(standalone_files)
broadcast_set = set(broadcast_files)
# Existing iOS app files reused by the standalone mirror app.
standalone_extra_files = [
    path for path in (
        "iOSApp/CoreBluetoothTransport.swift",
        "iOSApp/BackgroundKeepAlive.swift",
        "iOSApp/AudioSessionCoordinator.swift",
    ) if path in ios_set
]
standalone_extra_set = set(standalone_extra_files)

all_sources = sorted(core_set | ios_set | standalone_set | broadcast_set)
dash_sources = sorted(core_set | ios_set)
mirror_app_sources = sorted(core_set | standalone_set | standalone_extra_set)
extension_sources = sorted(core_set | broadcast_set)

# IDs
project_id = uid("project")
main_group_id = uid("group:main")
core_group_id = uid("group:core")
ios_group_id = uid("group:ios")
standalone_group_id = uid("group:standalone")
broadcast_group_id = uid("group:broadcast")
products_group_id = uid("group:products")

dash_product_id = uid("product:NinebotDash.app")
mirror_product_id = uid("product:NinebotMirror.app")
ext_product_id = uid("product:NinebotMirrorBroadcast.appex")

dash_target_id = uid("target:NinebotDash")
mirror_target_id = uid("target:NinebotMirror")
ext_target_id = uid("target:NinebotMirrorBroadcast")

dash_sources_phase_id = uid("phase:dash:sources")
dash_frameworks_phase_id = uid("phase:dash:frameworks")
dash_resources_phase_id = uid("phase:dash:resources")

mirror_sources_phase_id = uid("phase:mirrorapp:sources")
mirror_frameworks_phase_id = uid("phase:mirrorapp:frameworks")
mirror_resources_phase_id = uid("phase:mirrorapp:resources")
embed_phase_id = uid("phase:embed:extensions")

ext_sources_phase_id = uid("phase:ext:sources")
ext_frameworks_phase_id = uid("phase:ext:frameworks")
ext_resources_phase_id = uid("phase:ext:resources")

target_dep_id = uid("targetdep:mirrorapp->ext")
target_proxy_id = uid("proxy:mirrorapp->ext")

proj_cfg_list_id = uid("cfglist:project")
proj_debug_id = uid("cfg:project:debug")
proj_release_id = uid("cfg:project:release")
dash_cfg_list_id = uid("cfglist:dash")
dash_debug_id = uid("cfg:dash:debug")
dash_release_id = uid("cfg:dash:release")
mirror_cfg_list_id = uid("cfglist:mirrorapp")
mirror_debug_id = uid("cfg:mirrorapp:debug")
mirror_release_id = uid("cfg:mirrorapp:release")
ext_cfg_list_id = uid("cfglist:ext")
ext_debug_id = uid("cfg:ext:debug")
ext_release_id = uid("cfg:ext:release")

dash_info_ref_id = uid("fileref:iOSApp/Info.plist")
dash_assets_ref_id = uid("fileref:iOSApp/Assets.xcassets")
dash_assets_build_id = uid("buildfile:iOSApp/Assets.xcassets")
mirror_info_ref_id = uid("fileref:StandaloneMirrorApp/Info.plist")
mirror_assets_ref_id = uid("fileref:StandaloneMirrorApp/Assets.xcassets")
mirror_assets_build_id = uid("buildfile:StandaloneMirrorApp/Assets.xcassets")
ext_info_ref_id = uid("fileref:BroadcastExtension/Info.plist")
embed_build_id = uid("buildfile:embed:NinebotMirrorBroadcast.appex")

build_files = [
    f"\t\t{dash_assets_build_id} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {dash_assets_ref_id} /* Assets.xcassets */; }};",
    f"\t\t{mirror_assets_build_id} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {mirror_assets_ref_id} /* Assets.xcassets */; }};",
    f"\t\t{embed_build_id} /* NinebotMirrorBroadcast.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {ext_product_id} /* NinebotMirrorBroadcast.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};",
]
file_refs = [
    f'\t\t{dash_info_ref_id} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; name = "Info.plist"; path = "iOSApp/Info.plist"; sourceTree = "<group>"; }};',
    f'\t\t{dash_assets_ref_id} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; name = "Assets.xcassets"; path = "iOSApp/Assets.xcassets"; sourceTree = "<group>"; }};',
    f'\t\t{mirror_info_ref_id} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; name = "Info.plist"; path = "StandaloneMirrorApp/Info.plist"; sourceTree = "<group>"; }};',
    f'\t\t{mirror_assets_ref_id} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; name = "Assets.xcassets"; path = "StandaloneMirrorApp/Assets.xcassets"; sourceTree = "<group>"; }};',
    f'\t\t{ext_info_ref_id} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; name = "Info.plist"; path = "BroadcastExtension/Info.plist"; sourceTree = "<group>"; }};',
    f'\t\t{dash_product_id} /* NinebotDash.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = "NinebotDash.app"; sourceTree = BUILT_PRODUCTS_DIR; }};',
    f'\t\t{mirror_product_id} /* NinebotMirror.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = "NinebotMirror.app"; sourceTree = BUILT_PRODUCTS_DIR; }};',
    f'\t\t{ext_product_id} /* NinebotMirrorBroadcast.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = "NinebotMirrorBroadcast.appex"; sourceTree = BUILT_PRODUCTS_DIR; }};',
]

dash_build_ids = []
mirror_build_ids = []
ext_build_ids = []

for path in all_sources:
    name = os.path.basename(path)
    fref = uid(f"fileref:{path}")
    file_refs.append(
        f'\t\t{fref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = "{name}"; path = "{path}"; sourceTree = "<group>"; }};'
    )
    if path in core_set or path in ios_set:
        bfile = uid(f"buildfile:{path}")
        build_files.append(f"\t\t{bfile} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};")
        dash_build_ids.append(f"\t\t\t\t{bfile} /* {name} in Sources */,")
    if path in core_set or path in standalone_set or path in standalone_extra_set:
        bfile = uid(f"buildfile:mirrorapp:{path}")
        build_files.append(f"\t\t{bfile} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};")
        mirror_build_ids.append(f"\t\t\t\t{bfile} /* {name} in Sources */,")
    if path in core_set or path in broadcast_set:
        bfile = uid(f"buildfile:mirrorbroadcast:{path}")
        build_files.append(f"\t\t{bfile} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};")
        ext_build_ids.append(f"\t\t\t\t{bfile} /* {name} in Sources */,")

# Core, iOS, standalone and broadcast groups.
core_children = []
ios_children = [
    f"\t\t\t\t{dash_info_ref_id} /* Info.plist */,",
    f"\t\t\t\t{dash_assets_ref_id} /* Assets.xcassets */,",
]
standalone_children = [
    f"\t\t\t\t{mirror_info_ref_id} /* Info.plist */,",
    f"\t\t\t\t{mirror_assets_ref_id} /* Assets.xcassets */,",
]
broadcast_children = [
    f"\t\t\t\t{ext_info_ref_id} /* Info.plist */,",
]
for path in all_sources:
    name = os.path.basename(path)
    fref = uid(f"fileref:{path}")
    if path in core_set:
        core_children.append(f"\t\t\t\t{fref} /* {name} */,")
    elif path in ios_set:
        ios_children.append(f"\t\t\t\t{fref} /* {name} */,")
    elif path in standalone_set:
        standalone_children.append(f"\t\t\t\t{fref} /* {name} */,")
    else:
        broadcast_children.append(f"\t\t\t\t{fref} /* {name} */,")

# Resource files for the two apps.
dash_resource_ids = [
    f"\t\t\t\t{dash_assets_build_id} /* Assets.xcassets in Resources */,"
]
mirror_resource_ids = [
    f"\t\t\t\t{mirror_assets_build_id} /* Assets.xcassets in Resources */,"
]
for path in mirror_localized_resources:
    name = os.path.basename(path)
    fref = uid(f"fileref:{path}")
    bfile = uid(f"buildfile:mirrorapp:res:{path}")
    file_refs.append(
        f'\t\t{fref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = "{name}"; path = "{path}"; sourceTree = "<group>"; }};'
    )
    build_files.append(f"\t\t{bfile} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};")
    mirror_resource_ids.append(f"\t\t\t\t{bfile} /* {name} in Resources */,")
    standalone_children.append(f"\t\t\t\t{fref} /* {name} */,")
for path in core_resources:
    name = os.path.basename(path)
    fref = uid(f"fileref:{path}")
    bfile = uid(f"buildfile:{path}")
    lower_name = name.lower()
    if lower_name.endswith(".png"):
        ftype = "image.png"
    elif lower_name.endswith((".ttf", ".otf")):
        ftype = "file"
    else:
        ftype = "image.jpeg"
    file_refs.append(
        f'\t\t{fref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; name = "{name}"; path = "{path}"; sourceTree = "<group>"; }};'
    )
    build_files.append(f"\t\t{bfile} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};")
    dash_resource_ids.append(f"\t\t\t\t{bfile} /* {name} in Resources */,")
    core_children.append(f"\t\t\t\t{fref} /* {name} */,")

legal_children = []
for path in legal_files:
    name = os.path.basename(path)
    fref = uid(f"fileref:{path}")
    bfile = uid(f"buildfile:{path}")
    file_refs.append(
        f'\t\t{fref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = text; name = "{name}"; path = "{path}"; sourceTree = "<group>"; }};'
    )
    build_files.append(f"\t\t{bfile} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};")
    dash_resource_ids.append(f"\t\t\t\t{bfile} /* {name} in Resources */,")
    # License files also belong in the standalone app bundle.
    bfile_mirror = uid(f"buildfile:mirrorapp:legal:{path}")
    build_files.append(f"\t\t{bfile_mirror} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};")
    mirror_resource_ids.append(f"\t\t\t\t{bfile_mirror} /* {name} in Resources */,")
    legal_children.append(f"\t\t\t\t{fref} /* {name} */,")

main_children = [
    f"\t\t\t\t{core_group_id} /* NinebotDashCore */,",
    f"\t\t\t\t{ios_group_id} /* iOSApp */,",
    f"\t\t\t\t{standalone_group_id} /* StandaloneMirrorApp */,",
    f"\t\t\t\t{broadcast_group_id} /* BroadcastExtension */,",
    *legal_children,
    f"\t\t\t\t{products_group_id} /* Products */,",
]

pbxproj = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
		{target_proxy_id} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {project_id} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {ext_target_id};
			remoteInfo = NinebotMirrorBroadcast;
		}};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
		{embed_phase_id} /* Embed Foundation Extensions */ = {{
			isa = PBXCopyFilesBuildPhase;
			buildActionMask = 2147483647;
			dstPath = "";
			dstSubfolderSpec = 13;
			files = (
				{embed_build_id} /* NinebotMirrorBroadcast.appex in Embed Foundation Extensions */,
			);
			name = "Embed Foundation Extensions";
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{dash_frameworks_phase_id} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{mirror_frameworks_phase_id} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ext_frameworks_phase_id} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{main_group_id} = {{
			isa = PBXGroup;
			children = (
{chr(10).join(main_children)}
			);
			sourceTree = "<group>";
		}};
		{core_group_id} /* NinebotDashCore */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(core_children)}
			);
			name = NinebotDashCore;
			sourceTree = "<group>";
		}};
		{ios_group_id} /* iOSApp */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(ios_children)}
			);
			name = iOSApp;
			sourceTree = "<group>";
		}};
		{standalone_group_id} /* StandaloneMirrorApp */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(standalone_children)}
			);
			name = StandaloneMirrorApp;
			sourceTree = "<group>";
		}};
		{broadcast_group_id} /* BroadcastExtension */ = {{
			isa = PBXGroup;
			children = (
{chr(10).join(broadcast_children)}
			);
			name = BroadcastExtension;
			sourceTree = "<group>";
		}};
		{products_group_id} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{dash_product_id} /* NinebotDash.app */,
				{mirror_product_id} /* NinebotMirror.app */,
				{ext_product_id} /* NinebotMirrorBroadcast.appex */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{dash_target_id} /* NinebotDash */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {dash_cfg_list_id} /* Build configuration list for PBXNativeTarget "NinebotDash" */;
			buildPhases = (
				{dash_sources_phase_id} /* Sources */,
				{dash_frameworks_phase_id} /* Frameworks */,
				{dash_resources_phase_id} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = NinebotDash;
			productName = NinebotDash;
			productReference = {dash_product_id} /* NinebotDash.app */;
			productType = "com.apple.product-type.application";
		}};
		{mirror_target_id} /* NinebotMirror */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {mirror_cfg_list_id} /* Build configuration list for PBXNativeTarget "NinebotMirror" */;
			buildPhases = (
				{mirror_sources_phase_id} /* Sources */,
				{mirror_frameworks_phase_id} /* Frameworks */,
				{mirror_resources_phase_id} /* Resources */,
				{embed_phase_id} /* Embed Foundation Extensions */,
			);
			buildRules = (
			);
			dependencies = (
				{target_dep_id} /* PBXTargetDependency */,
			);
			name = NinebotMirror;
			productName = NinebotMirror;
			productReference = {mirror_product_id} /* NinebotMirror.app */;
			productType = "com.apple.product-type.application";
		}};
		{ext_target_id} /* NinebotMirrorBroadcast */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {ext_cfg_list_id} /* Build configuration list for PBXNativeTarget "NinebotMirrorBroadcast" */;
			buildPhases = (
				{ext_sources_phase_id} /* Sources */,
				{ext_frameworks_phase_id} /* Frameworks */,
				{ext_resources_phase_id} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = NinebotMirrorBroadcast;
			productName = NinebotMirrorBroadcast;
			productReference = {ext_product_id} /* NinebotMirrorBroadcast.appex */;
			productType = "com.apple.product-type.app-extension";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{project_id} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1600;
				LastUpgradeCheck = 1600;
				TargetAttributes = {{
					{dash_target_id} = {{
						CreatedOnToolsVersion = 16.0;
					}};
					{mirror_target_id} = {{
						CreatedOnToolsVersion = 16.0;
					}};
					{ext_target_id} = {{
						CreatedOnToolsVersion = 16.0;
					}};
				}};
			}};
			buildConfigurationList = {proj_cfg_list_id} /* Build configuration list for PBXProject "NinebotDash" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = zh_CN;
			hasScannedForEncodings = 0;
			knownRegions = (
				zh_CN,
				en,
				Base,
			);
			mainGroup = {main_group_id};
			productRefGroup = {products_group_id} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{dash_target_id} /* NinebotDash */,
				{mirror_target_id} /* NinebotMirror */,
				{ext_target_id} /* NinebotMirrorBroadcast */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{dash_resources_phase_id} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(dash_resource_ids)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{mirror_resources_phase_id} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(mirror_resource_ids)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ext_resources_phase_id} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{dash_sources_phase_id} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(dash_build_ids)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{mirror_sources_phase_id} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(mirror_build_ids)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ext_sources_phase_id} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(ext_build_ids)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		{target_dep_id} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {ext_target_id} /* NinebotMirrorBroadcast */;
			targetProxy = {target_proxy_id} /* PBXContainerItemProxy */;
		}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		{proj_debug_id} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_TESTABILITY = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 5.0;
			}};
			name = Debug;
		}};
		{proj_release_id} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_VERSION = 5.0;
				VALIDATE_PRODUCT = YES;
			}};
			name = Release;
		}};
		{dash_debug_id} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 35;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = iOSApp/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.7.2;
				PRODUCT_BUNDLE_IDENTIFIER = com.zyfzsi.ninebotdash;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Debug;
		}};
		{dash_release_id} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 35;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = iOSApp/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.7.2;
				PRODUCT_BUNDLE_IDENTIFIER = com.zyfzsi.ninebotdash;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Release;
		}};
		{mirror_debug_id} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 3;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = StandaloneMirrorApp/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.zyfzsi.ninebotmirror;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Debug;
		}};
		{mirror_release_id} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 3;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = StandaloneMirrorApp/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.zyfzsi.ninebotmirror;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Release;
		}};
		{ext_debug_id} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				APPLICATION_EXTENSION_API_ONLY = YES;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 3;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = BroadcastExtension/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
					"@executable_path/../../Frameworks",
				);
				MARKETING_VERSION = 1.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.zyfzsi.ninebotmirror.broadcast;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SKIP_INSTALL = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Debug;
		}};
		{ext_release_id} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				APPLICATION_EXTENSION_API_ONLY = YES;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 3;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = BroadcastExtension/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
					"@executable_path/../../Frameworks",
				);
				MARKETING_VERSION = 1.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.zyfzsi.ninebotmirror.broadcast;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SKIP_INSTALL = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1,2";
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{proj_cfg_list_id} /* Build configuration list for PBXProject "NinebotDash" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{proj_debug_id} /* Debug */,
				{proj_release_id} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{dash_cfg_list_id} /* Build configuration list for PBXNativeTarget "NinebotDash" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{dash_debug_id} /* Debug */,
				{dash_release_id} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{mirror_cfg_list_id} /* Build configuration list for PBXNativeTarget "NinebotMirror" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{mirror_debug_id} /* Debug */,
				{mirror_release_id} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{ext_cfg_list_id} /* Build configuration list for PBXNativeTarget "NinebotMirrorBroadcast" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{ext_debug_id} /* Debug */,
				{ext_release_id} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {project_id} /* Project object */;
}}
"""

with open(os.path.join(PROJ_DIR, "project.pbxproj"), "w", encoding="utf-8") as f:
    f.write(pbxproj)


def make_scheme(app_target_id: str, app_name: str) -> str:
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{app_target_id}" BuildableName = "{app_name}.app" BlueprintName = "{app_name}" ReferencedContainer = "container:NinebotDash.xcodeproj"/>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{app_target_id}" BuildableName = "{app_name}.app" BlueprintName = "{app_name}" ReferencedContainer = "container:NinebotDash.xcodeproj"/>
      </BuildableProductRunnable>
   </LaunchAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"/>
</Scheme>
"""


for scheme_name, target_id, app_name in (
    ("NinebotDash", dash_target_id, "NinebotDash"),
    ("NinebotMirror", mirror_target_id, "NinebotMirror"),
):
    with open(os.path.join(SCHEME_DIR, f"{scheme_name}.xcscheme"), "w", encoding="utf-8") as f:
        f.write(make_scheme(target_id, app_name))

print(
    f"Generated {PROJ_DIR}/project.pbxproj with {len(all_sources)} Swift sources "
    f"(NinebotDash={len(dash_sources)}, NinebotMirror={len(mirror_app_sources)}, "
    f"NinebotMirrorBroadcast={len(extension_sources)}), {len(core_resources)} theme resources, "
    f"{len(legal_files)} legal docs."
)
