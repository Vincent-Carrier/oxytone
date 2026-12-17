(: The paths already in the cache, for seed/prerender.xq to skip. A job of its
   own, so that query never locks `normalized`. :)
db:list('normalized')
