return {
  {
    dir = vim.fn.stdpath("config") .. "/local/comment-review",
    name = "comment-review",
    ft = "markdown",
    dependencies = { "folke/snacks.nvim" },
    config = function()
      require("comment_review").setup()
    end,
  },
}
