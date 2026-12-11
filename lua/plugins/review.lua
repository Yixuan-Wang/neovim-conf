return {
  {
    dir = vim.fn.stdpath("config") .. "/local/markdown-directives",
    name = "markdown-directives",
    lazy = true,
  },
  {
    dir = vim.fn.stdpath("config") .. "/local/comment-review",
    name = "comment-review",
    main = "comment_review",
    dependencies = { "markdown-directives" },
    cmd = "CommentReview",
    opts = {},
  },
}
