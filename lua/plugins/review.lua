local review_patterns = { "*.review.md", "*.review.*.md" }

return {
  {
    dir = vim.fn.stdpath("config") .. "/local/markdown-directives",
    name = "markdown-directives",
    lazy = true,
  },
  {
    dir = vim.fn.stdpath("config") .. "/local/markdown-review",
    name = "markdown-review",
    main = "markdown_review",
    dependencies = { "markdown-directives" },
    cmd = "MarkdownReview",
    event = { { event = { "BufReadPost", "BufNewFile" }, pattern = review_patterns } },
    opts = { patterns = review_patterns },
  },
}
