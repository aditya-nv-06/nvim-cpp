return {
  {
    "aditya-nv-06/nvim-cpp",
    name = "nvim-cpp",
    event = { "BufReadPre", "BufNewFile" },
    opts = {},
    config = function(_, opts)
      require("nvim-cpp").setup(opts)
    end,
  },
}
