
(() => {
  const cfg = window.RIA_CONFIG;

  const db = window.supabase.createClient(
    cfg.SUPABASE_URL,
    cfg.SUPABASE_ANON_KEY
  );

  const $ = id => document.getElementById(id);

  let currentUser = null;

  function escapeHtml(value) {
    return String(value ?? "").replace(/[&<>"']/g, c => ({
      "&": "&amp;",
      "<": "&lt;",
      ">": "&gt;",
      '"': "&quot;",
      "'": "&#39;"
    }[c]));
  }

  function message(id, text, success = false) {
    $(id).textContent = text;
    $(id).style.color = success ? "#36764a" : "#a45e6e";
  }

  async function isAdmin(user) {
    if (!user) return false;

    const { data, error } = await db
      .from("admin_users")
      .select("user_id")
      .eq("user_id", user.id)
      .maybeSingle();

    return !error && !!data;
  }

  async function showSession() {
    const { data: { session } } = await db.auth.getSession();

    if (session && await isAdmin(session.user)) {
      currentUser = session.user;

      $("login-panel").hidden = true;
      $("dashboard").hidden = false;

      $("admin-email").textContent = session.user.email || "";

      await loadProducts();
    } else {
      if (session) await db.auth.signOut();

      currentUser = null;
      $("login-panel").hidden = false;
      $("dashboard").hidden = true;
    }
  }

  $("login-form").addEventListener("submit", async e => {
    e.preventDefault();

    const button = $("login-button");
    button.disabled = true;
    button.textContent = "SIGNING IN...";

    message("login-message", "");

    const { data, error } = await db.auth.signInWithPassword({
      email: $("email").value.trim(),
      password: $("password").value
    });

    if (error) {
      message("login-message", error.message);
    } else if (!await isAdmin(data.user)) {
      await db.auth.signOut();
      message("login-message", "This account is not authorised to manage this store.");
    } else {
      await showSession();
    }

    button.disabled = false;
    button.textContent = "SIGN IN SECURELY ↗";
  });

  $("sign-out").addEventListener("click", async () => {
    await db.auth.signOut();
    location.reload();
  });

  $("refresh-products").addEventListener("click", loadProducts);

  $("product-form").addEventListener("submit", async e => {
    e.preventDefault();

    if (!currentUser || !await isAdmin(currentUser)) {
      message("product-message", "Your administrator session has expired. Sign in again.");
      return;
    }

    const file = $("p-image").files[0];

    if (!file) {
      message("product-message", "Select a product image.");
      return;
    }

    if (!["image/jpeg", "image/png", "image/webp"].includes(file.type) ||
        file.size > 5 * 1024 * 1024) {
      message("product-message", "Use JPG, PNG or WebP images under 5 MB.");
      return;
    }

    const price = Number($("p-price").value);

    if (!Number.isSafeInteger(price) || price < 0) {
      message("product-message", "Enter a valid price in UGX.");
      return;
    }

    const button = $("save-product");
    button.disabled = true;
    button.textContent = "UPLOADING...";

    let imagePath = null;

    try {
      const safeName = file.name
        .toLowerCase()
        .replace(/[^a-z0-9._-]/g, "-");

      imagePath = `${crypto.randomUUID()}-${safeName}`;

      const { error: uploadError } = await db.storage
        .from("nail-products")
        .upload(imagePath, file, {
          upsert: false,
          contentType: file.type
        });

      if (uploadError) throw uploadError;

      const { data: imageData } = db.storage
        .from("nail-products")
        .getPublicUrl(imagePath);

      const record = {
        name: $("p-name").value.trim(),
        price_ugx: price,
        category: $("p-category").value,
        description: $("p-description").value.trim(),
        image_url: imageData.publicUrl,
        image_path: imagePath,
        active: $("p-active").checked
      };

      const { error } = await db
        .from("products")
        .insert(record);

      if (error) throw error;

      $("product-form").reset();
      $("p-active").checked = true;

      message("product-message", "Product uploaded successfully!", true);

      await loadProducts();

    } catch (error) {
      console.error(error);

      if (imagePath) {
        await db.storage.from("nail-products").remove([imagePath]);
      }

      message("product-message", error.message || "Product upload failed.");

    } finally {
      button.disabled = false;
      button.textContent = "UPLOAD PRODUCT";
    }
  });

  async function loadProducts() {
    $("admin-products").innerHTML =
      '<p class="admin-muted">Loading products...</p>';

    const { data, error } = await db
      .from("products")
      .select("*")
      .order("created_at", { ascending: false });

    if (error) {
      $("admin-products").textContent = error.message;
      return;
    }

    if (!data.length) {
      $("admin-products").innerHTML =
        '<p class="admin-muted">No products uploaded yet.</p>';
      return;
    }

    $("admin-products").innerHTML = data.map(p => `
      <div class="admin-product">

        <img src="${escapeHtml(p.image_url)}" alt="">

        <div>
          <strong>${escapeHtml(p.name)}</strong>

          <small>
            UGX ${Number(p.price_ugx).toLocaleString("en-UG")}
            · ${escapeHtml(p.category)}
          </small>

          <span class="status-pill ${p.active ? "live" : ""}">
            ${p.active ? "Published" : "Hidden"}
          </span>
        </div>

        <div class="admin-product-actions">

          <button
            data-toggle="${p.id}"
            data-active="${p.active}">
            ${p.active ? "Hide" : "Publish"}
          </button>

          <button
            class="delete"
            data-delete="${p.id}">
            Delete
          </button>

        </div>
      </div>
    `).join("");

    $("admin-products").querySelectorAll("[data-toggle]").forEach(b => {
      b.addEventListener("click", () =>
        toggleProduct(b.dataset.toggle, b.dataset.active === "true")
      );
    });

    $("admin-products").querySelectorAll("[data-delete]").forEach(b => {
      b.addEventListener("click", () =>
        deleteProduct(b.dataset.delete)
      );
    });
  }

  async function toggleProduct(id, active) {
    if (!currentUser || !await isAdmin(currentUser)) return;

    const { error } = await db
      .from("products")
      .update({ active: !active })
      .eq("id", id);

    if (error) {
      alert(error.message);
    } else {
      await loadProducts();
    }
  }

  async function deleteProduct(id) {
    if (!currentUser || !await isAdmin(currentUser)) return;

    if (!confirm("Are you sure you want to delete this product?")) return;

    const { data: product, error: readError } = await db
      .from("products")
      .select("image_path")
      .eq("id", id)
      .single();

    if (readError) {
      alert(readError.message);
      return;
    }

    const { error } = await db
      .from("products")
      .delete()
      .eq("id", id);

    if (error) {
      alert(error.message);
      return;
    }

    if (product.image_path) {
      const { error: imageError } = await db.storage
        .from("nail-products")
        .remove([product.image_path]);

      if (imageError) {
        console.error("Image cleanup failed:", imageError);
      }
    }

    await loadProducts();
  }

  showSession();
})();
