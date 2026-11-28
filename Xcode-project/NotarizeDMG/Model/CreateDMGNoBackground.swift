import Foundation

/// Builds the DMG with sindresorhus' create-dmg (npm) but with our own window design
/// (see `DMGWindowDesign`): no background picture, only the icons and an arrow.
///
/// create-dmg has no option to change its background, so instead of running its CLI we
/// run a small Node script that uses create-dmg's own pieces, as installed: `appdmg`
/// (which writes the window layout without scripting the Finder, so it works on Tahoe),
/// `compose-icon.js` (the volume icon with the app icon on it) and `sla.js` (license
/// agreement). Name, format (ULFO, APFS) and volume title follow create-dmg. The DMG is
/// not code signed here: the next step signs it with the identity set in Settings.
///
/// If the installed create-dmg is not the npm package (for example Homebrew's shell
/// script of the same name) `prepare` returns nil and the caller runs create-dmg as is.
struct CreateDMGNoBackground {
    struct Invocation {
        let executable: String
        let arguments: [String]
        let workDirectory: URL
    }

    /// The npm package folder of create-dmg (holding `package.json`, `cli.js`), or nil.
    static func packageDirectory(forCreateDMGAt createDMGPath: String) -> URL? {
        let resolved = URL(fileURLWithPath: createDMGPath).resolvingSymlinksInPath()
        let directory = resolved.deletingLastPathComponent()
        let packageJSON = directory.appendingPathComponent("package.json")
        guard
            resolved.lastPathComponent == "cli.js",
            let data = try? Data(contentsOf: packageJSON),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            object["name"] as? String == "create-dmg"
        else {
            return nil
        }
        let fm = FileManager.default
        let hasAppdmg = [
            directory.appendingPathComponent("node_modules/appdmg"),
            directory.deletingLastPathComponent().appendingPathComponent("appdmg"),
        ].contains { fm.fileExists(atPath: $0.path) }
        return hasAppdmg ? directory : nil
    }

    /// Writes the Node script and the arrow images to a new temporary folder and returns
    /// how to run it. The caller removes `workDirectory` afterwards.
    static func prepare(createDMGPath: String, appURL: URL, outputFolder: URL) -> Invocation? {
        guard let packageDirectory = packageDirectory(forCreateDMGAt: createDMGPath) else {
            return nil
        }
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("NotarizeDMG-create-dmg", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let background = try DMGWindowDesign.writeArrowPNGs(to: work)
            let script = work.appendingPathComponent("build-dmg.mjs")
            try nodeScript.write(to: script, atomically: true, encoding: .utf8)

            let layout: [String: Int] = [
                "windowWidth": DMGWindowDesign.windowWidth,
                "windowHeight": DMGWindowDesign.windowHeight,
                "iconSize": DMGWindowDesign.iconSize,
                "iconY": DMGWindowDesign.iconY,
                "appX": DMGWindowDesign.appX,
                "applicationsX": DMGWindowDesign.applicationsX,
            ]
            let layoutData = try JSONSerialization.data(withJSONObject: layout, options: [.sortedKeys])
            let layoutJSON = String(decoding: layoutData, as: UTF8.self)

            // `env node` finds node through the PATH that the caller's shell() sets up,
            // exactly as create-dmg's own `#!/usr/bin/env node` does.
            return Invocation(
                executable: "/usr/bin/env",
                arguments: [
                    "node", script.path,
                    packageDirectory.path, appURL.path, outputFolder.path,
                    background.path, layoutJSON,
                ],
                workDirectory: work
            )
        } catch {
            try? FileManager.default.removeItem(at: work)
            return nil
        }
    }

    // Mirrors create-dmg 8.x's cli.js with our background, window size and icon positions.
    private static let nodeScript = #"""
        import process from 'node:process';
        import path from 'node:path';
        import fs from 'node:fs';
        import {createRequire} from 'node:module';
        import {pathToFileURL} from 'node:url';
        import {execFileSync} from 'node:child_process';

        const [packageDir, appPath, destinationPath, background, layoutJSON] = process.argv.slice(2);
        const layout = JSON.parse(layoutJSON);
        const requireFromPackage = createRequire(path.join(packageDir, 'package.json'));
        const load = async file => (await import(pathToFileURL(file).href)).default;

        const fail = message => {
        	console.error(`✖ ${message}`);
        	process.exit(1);
        };

        let appdmg;
        try {
        	appdmg = await load(requireFromPackage.resolve('appdmg'));
        } catch (error) {
        	fail(`Could not load appdmg from create-dmg: ${error}`);
        }

        const infoPlistPath = path.join(appPath, 'Contents/Info.plist');
        let appInfo;
        try {
        	appInfo = JSON.parse(execFileSync('/usr/bin/plutil', ['-convert', 'json', '-o', '-', infoPlistPath], {encoding: 'utf8'}));
        } catch (error) {
        	fail(`Could not read ${infoPlistPath}: ${error.message}`);
        }

        const appName = appInfo.CFBundleDisplayName ?? appInfo.CFBundleName;
        if (!appName) {
        	fail('The app must have `CFBundleDisplayName` or `CFBundleName` defined in its `Info.plist`.');
        }

        const version = appInfo.CFBundleShortVersionString;
        const dmgFilename = version ? `${appName} ${version}.dmg` : `${appName}.dmg`;
        const dmgPath = path.join(destinationPath, dmgFilename);
        if (appName.length > 27) {
        	fail('The disk image title cannot exceed 27 characters. This is a limitation in a dependency: https://github.com/LinusU/node-alias/issues/7');
        }

        let composedIconPath;
        if (appInfo.CFBundleIconFile) {
        	try {
        		console.log('ℹ Creating icon');
        		const composeIcon = await load(path.join(packageDir, 'compose-icon.js'));
        		const iconName = appInfo.CFBundleIconFile.replace(/\.icns$/, '');
        		composedIconPath = await composeIcon(path.join(appPath, 'Contents/Resources', `${iconName}.icns`));
        	} catch (error) {
        		console.log(`⚠ Could not create the volume icon, using the default one (${error?.message ?? error})`);
        	}
        }

        console.log('ℹ Window design: no background picture, only icons and arrow');

        const ee = appdmg({
        	target: dmgPath,
        	basepath: process.cwd(),
        	specification: {
        		title: appName,
        		icon: composedIconPath,
        		background,
        		'icon-size': layout.iconSize,
        		format: 'ULFO',
        		filesystem: 'APFS',
        		window: {size: {width: layout.windowWidth, height: layout.windowHeight}},
        		contents: [
        			{x: layout.appX, y: layout.iconY, type: 'file', path: appPath},
        			{x: layout.applicationsX, y: layout.iconY, type: 'link', path: '/Applications'},
        		],
        	},
        });

        ee.on('progress', info => {
        	if (info.type === 'step-begin') {
        		console.log(`ℹ ${info.title}`);
        	}
        });

        ee.on('finish', async () => {
        	try {
        		const sla = await load(path.join(packageDir, 'sla.js'));
        		console.log('ℹ Adding Software License Agreement if needed');
        		await sla(dmgPath);
        	} catch (error) {
        		console.log(`⚠ Software License Agreement skipped (${error?.stderr?.trim() ?? error?.message ?? error})`);
        	}

        	console.log('ℹ Code signing: done in the next step');
        	console.log(`✔ Created "${dmgFilename}"`);
        });

        ee.on('error', error => {
        	fail(`Building the DMG failed. ${error}`);
        });
        """#
}
