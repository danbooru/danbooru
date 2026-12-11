const webpack = require("webpack");
const CompressionPlugin = require("compression-webpack-plugin");
const { env, generateWebpackConfig } = require("shakapacker");

module.exports = generateWebpackConfig({
//  output: {
//    library: "Danbooru",
//  },
  plugins: [
    // Most of our modules use a bare `$` without importing it. jQuery's packaged
    // build doesn't define window.$ (only the unbundled src/ build we used to alias
    // to did), so resolve `$` through the module graph instead of a global.
    new webpack.ProvidePlugin({
      $: ["jquery", "default"],
      jQuery: ["jquery", "default"],
    }),
  ],
  module: {
    rules: [{
      test: /\.wasm$/,
      type: 'asset/resource',
      generator: {
        filename: 'js/[name][ext]'
      }
    }]
  },
});

// XXX Hack to force sass-loader to use the modern API to avoid deprecation warnings.
// https://sass-lang.com/documentation/breaking-changes/legacy-js-api/
let sassRule = module.exports.module.rules.find(rule => /sass/.test(rule.test));
let sassLoader = sassRule.use.find(loader => /sass-loader/.test(loader.loader));
sassLoader.options.api = "modern";

// The manifest lists each font a chunk uses under the chunk's name (`application.woff`), so these keys point to whichever
// font was processed last, which changes between builds. Drop them, so the build is reproducible. Each font is still
// listed under its own name (`static/lora-latin-700-italic.woff`).
let manifestPlugin = module.exports.plugins.find(plugin => plugin.constructor.name === "WebpackAssetsManifest");
manifestPlugin.hooks.customize.tap("Danbooru", entry => {
  return (entry && !entry.key.includes("/") && entry.value.includes("/static/")) ? false : entry;
});

// In the dev server, a rebuild sometimes hangs forever when files change mid-build (e.g. during a git checkout), and
// every request for an asset then waits on it. Webpack can't cancel a build, so exit and let Docker restart the server.
if (env.runningWebpackDevServer) {
  let timer = null;
  module.exports.plugins.push({
    apply(compiler) {
      compiler.hooks.watchRun.tap("BuildTimeout", () => {
        clearTimeout(timer);
        timer = setTimeout(() => {
          console.error("Build has been stuck for 30 seconds, exiting so the dev server restarts.");
          process.exit(1);
        }, 30 * 1000);
      });
      compiler.hooks.done.tap("BuildTimeout", () => clearTimeout(timer));
      compiler.hooks.failed.tap("BuildTimeout", () => clearTimeout(timer));
    },
  });
}

// In production, Shakapacker precompresses assets with both gzip and brotli. Use gzip only, because brotli doubles the
// build time and nginx only serves the .gz files, and also compress .wasm files.
if (module.exports.plugins.some(plugin => plugin instanceof CompressionPlugin)) {
  module.exports.plugins = module.exports.plugins.filter(plugin => !(plugin instanceof CompressionPlugin));
  module.exports.plugins.push(new CompressionPlugin({ test: /\.(js|css|html|json|ico|svg|eot|otf|ttf|map|wasm)$/ }));
}
