
(() => {
  const cfg = window.RIA_CONFIG;

  if (!window.supabase || !cfg) {
    console.error("Supabase configuration or library missing.");
    return;
  }

  const db = window.supabase.createClient(
    cfg.SUPABASE_URL,
    cfg.SUPABASE_ANON_KEY
  );

  const $ = id => document.getElementById(id);
  const money = n => "UGX " + Number(n || 0).toLocaleString("en-UG");

  let products = [];
  let cart = [];
  let category = "All";

  $("year").textContent = new Date().getFullYear();

  function escapeHtml(value) {
    return String(value ?? "").replace(/[&<>"']/g, c => ({
      "&": "&amp;",
      "<": "&lt;",
      ">": "&gt;",
      '"': "&quot;",
      "'": "&#39;"
    }[c]));
  }

  function toast(message) {
    const el = $("toast");
    el.textContent = message;
    el.classList.add("show");
    setTimeout(() => el.classList.remove("show"), 2300);
  }

  async function loadProducts() {
    $("product-grid").innerHTML =
      '<div class="loading-state">Loading nail collection...</div>';

    const { data, error } = await db
      .from("products")
      .select("id,name,description,price_ugx,category,image_url")
      .eq("active", true)
      .order("created_at", { ascending: false });

    if (error) {
      console.error(error);
      $("product-grid").innerHTML =
        '<div class="empty-state">Unable to load products. Please refresh or contact us on WhatsApp.</div>';
      return;
    }

    products = data || [];
    renderProducts();
  }

  function renderProducts() {
    const query = $("product-search").value.trim().toLowerCase();

    const shown = products.filter(p =>
      (category === "All" || p.category === category) &&
      `${p.name} ${p.description || ""} ${p.category || ""}`
        .toLowerCase().includes(query)
    );

    if (!shown.length) {
      $("product-grid").innerHTML = `
        <div class="empty-state">
          ${products.length
            ? "No nail sets match your search."
            : "Our nail collection is being prepared. Please check back soon."}
        </div>`;
      return;
    }

    $("product-grid").innerHTML = shown.map(p => `
      <article class="product-card">
        <div class="product-image">
          <img src="${escapeHtml(p.image_url)}"
               alt="${escapeHtml(p.name)}" loading="lazy">
          <span class="product-tag">${escapeHtml(p.category)}</span>
        </div>
        <div class="product-info">
          <span class="product-category">RIA NAIL BADDIE</span>
          <h3>${escapeHtml(p.name)}</h3>
          <p class="product-description">${escapeHtml(p.description || "Beautiful press-on nail set.")}</p>
          <div class="product-bottom">
            <span class="product-price">${money(p.price_ugx)}</span>
            <button class="add-button" data-add="${p.id}" aria-label="Add to bag">+</button>
          </div>
        </div>
      </article>
    `).join("");

    $("product-grid").querySelectorAll("[data-add]").forEach(button => {
      button.addEventListener("click", () => addToCart(button.dataset.add));
    });
  }

  function addToCart(id) {
    const p = products.find(x => String(x.id) === String(id));
    if (!p) return;

    const existing = cart.find(x => x.id === p.id);

    if (existing) existing.qty++;
    else cart.push({ ...p, qty: 1 });

    renderCart();
    toast(p.name + " added to your bag.");
  }

  function changeQty(id, delta) {
    const item = cart.find(x => String(x.id) === String(id));
    if (!item) return;

    item.qty += delta;

    if (item.qty <= 0) {
      cart = cart.filter(x => x.id !== item.id);
    }

    renderCart();
  }

  function renderCart() {
    const count = cart.reduce((sum, x) => sum + x.qty, 0);
    const total = cart.reduce((sum, x) => sum + x.price_ugx * x.qty, 0);

    $("cart-count").textContent = count;
    $("cart-title-count").textContent = `(${count})`;
    $("cart-total").textContent = money(total);

    $("cart-items").innerHTML = cart.length
      ? cart.map(x => `
        <div class="cart-item">
          <img src="${escapeHtml(x.image_url)}" alt="">
          <div>
            <h4>${escapeHtml(x.name)}</h4>
            <small>${money(x.price_ugx)} each</small>
            <div class="qty-control">
              <button data-qty="${x.id}" data-delta="-1">−</button>
              <span>${x.qty}</span>
              <button data-qty="${x.id}" data-delta="1">+</button>
            </div>
          </div>
          <span class="cart-item-price">${money(x.price_ugx * x.qty)}</span>
        </div>
      `).join("")
      : '<p class="empty-cart">Your bag is waiting for something pretty.</p>';

    $("cart-items").querySelectorAll("[data-qty]").forEach(b => {
      b.addEventListener("click", () =>
        changeQty(b.dataset.qty, Number(b.dataset.delta))
      );
    });
  }

  function openCart(open) {
    $("cart-drawer").classList.toggle("open", open);
    $("cart-overlay").classList.toggle("open", open);
    $("cart-drawer").setAttribute("aria-hidden", String(!open));
    document.body.style.overflow = open ? "hidden" : "";
  }

  $("cart-open").addEventListener("click", () => openCart(true));
  $("cart-close").addEventListener("click", () => openCart(false));
  $("cart-overlay").addEventListener("click", () => openCart(false));

  $("product-search").addEventListener("input", renderProducts);

  $("category-tabs").querySelectorAll("button").forEach(b => {
    b.addEventListener("click", () => {
      category = b.dataset.category;

      $("category-tabs").querySelectorAll("button").forEach(x => {
        x.classList.toggle("active", x === b);
      });

      renderProducts();
    });
  });

  $("checkout-button").addEventListener("click", () => {
    if (!cart.length) {
      toast("Your shopping bag is empty.");
      return;
    }

    const name = $("customer-name").value.trim();

    if (!name) {
      $("customer-name").focus();
      toast("Please enter your name.");
      return;
    }

    const notes = $("customer-notes").value.trim();

    const total = cart.reduce(
      (sum, x) => sum + x.price_ugx * x.qty, 0
    );

    const lines = cart.map(x =>
      `- ${x.name} x ${x.qty} = ${money(x.price_ugx * x.qty)}`
    );

    const message = [
      "Hello Ria Nail Baddie!",
      "I would like to place an order.",
      "",
      "Customer: " + name,
      "",
      "ORDER:",
      ...lines,
      "",
      "Subtotal: " + money(total),
      "",
      "Notes: " + (notes || "None"),
      "",
      "Please confirm availability and delivery or pickup details.",
      "Thank you!"
    ].join("\n");

    const url = "https://wa.me/" +
      cfg.WHATSAPP_NUMBER +
      "?text=" + encodeURIComponent(message);

    window.open(url, "_blank", "noopener,noreferrer");
  });

  renderCart();
  loadProducts();
})();
