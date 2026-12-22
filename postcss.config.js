// Nothing else removes comments in production, since we don't minify our CSS. Keep license comments (`/*! ... */`).
const stripComments = {
  postcssPlugin: "strip-comments",
  Comment(comment) {
    if (!comment.text.startsWith("!")) {
      comment.remove();
    }
  },
};

module.exports = {
  plugins: [
    stripComments,
    require('postcss-import'),
    require('postcss-preset-env')({
      stage: 3,
      features: {
        'nesting-rules': true,
      },
    })
  ]
}
