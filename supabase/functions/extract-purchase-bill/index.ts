// Supabase Edge Function: extract-purchase-bill
// Runtime: Deno / TypeScript
// Extracts structured invoice data from clothing & textile purchase bills using Gemini Vision API

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function uint8ArrayToBase64(bytes: Uint8Array): string {
  const chunkSize = 0x2000;
  const chunks: string[] = [];
  for (let i = 0; i < bytes.length; i += chunkSize) {
    const sub = bytes.subarray(i, Math.min(i + chunkSize, bytes.length));
    chunks.push(String.fromCharCode(...sub));
  }
  return btoa(chunks.join(""));
}

function parseJsonResponse(rawText: string): Record<string, unknown> {
  const cleaned = rawText
    .trim()
    .replace(/^```(?:json)?\s*/i, "")
    .replace(/\s*```$/i, "")
    .trim();
  try {
    return JSON.parse(cleaned) as Record<string, unknown>;
  } catch (_) {
    const start = cleaned.indexOf("{");
    const end = cleaned.lastIndexOf("}");
    if (start !== -1 && end > start) {
      return JSON.parse(cleaned.slice(start, end + 1)) as Record<string, unknown>;
    }
    throw new Error(`Invalid JSON returned by AI model: ${cleaned.slice(0, 200)}`);
  }
}

const EXCLUDED_MODEL_TOKENS = [
  "-tts",
  "tts",
  "audio",
  "live",
  "-image",
  "imagen",
  "embedding",
  "robotics",
  "computer-use",
  "deep-research",
  "aqa",
  "bisect",
];

function isValidOcrModel(cleanName: string): boolean {
  const lower = cleanName.toLowerCase();
  if (!lower.startsWith("gemini-")) return false;
  return !EXCLUDED_MODEL_TOKENS.some((tok) => lower.includes(tok));
}

function modelPriorityScore(cleanName: string): number {
  const lower = cleanName.toLowerCase();
  let score = 0;
  if (lower.includes("3.5")) score += 400;
  else if (lower.includes("3-") || lower.includes("3.")) score += 350;
  else if (lower.includes("2.5")) score += 300;
  else if (lower.includes("2.0")) score += 200;

  if (lower.includes("flash-lite")) score += 50;
  else if (lower.includes("flash")) score += 45;
  else if (lower.includes("pro")) score += 30;

  if (!lower.includes("preview") && !lower.includes("exp")) score += 10;
  return score;
}

function isModelRetryableOrSkip(status: number, bodyText: string): boolean {
  if (status === 404 || status === 429 || status >= 500) return true;
  if (status === 400) {
    const lower = bodyText.toLowerCase();
    // Skip models that reject image/PDF modality or JSON mode, but abort on API key / bad payload
    return (
      lower.includes("modality") ||
      lower.includes("not enabled for") ||
      lower.includes("not supported") ||
      lower.includes("mime type")
    );
  }
  return false;
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const geminiApiKey = Deno.env.get("GEMINI_API_KEY") ?? "";

    if (!geminiApiKey) {
      throw new Error("GEMINI_API_KEY environment variable is not configured in Supabase secrets.");
    }

    const supabase = supabaseUrl && supabaseServiceKey
      ? createClient(supabaseUrl, supabaseServiceKey)
      : null;

    const {
      storagePath,
      fileBase64,
      mimeType,
      branchId,
      originalFileName,
      fileSize,
    } = await req.json();

    let base64Data = typeof fileBase64 === "string" ? fileBase64.trim() : "";
    let resolvedSize = typeof fileSize === "number" ? fileSize : 0;
    let rawFileBytes: Uint8Array | null = null;
    let downloadedFromStorage = false;

    if (!base64Data) {
      if (!storagePath) {
        throw new Error("Either fileBase64 or storagePath is required.");
      }
      if (!supabase) {
        throw new Error("Supabase URL or Service Role Key is not configured to download storagePath.");
      }

      const { data: fileBlob, error: downloadError } = await supabase.storage
        .from("purchase-bills")
        .download(storagePath);

      if (downloadError || !fileBlob) {
        throw new Error(`Failed to download bill from storage: ${downloadError?.message}`);
      }

      const arrayBuffer = await fileBlob.arrayBuffer();
      const bytes = new Uint8Array(arrayBuffer);
      rawFileBytes = bytes;
      base64Data = uint8ArrayToBase64(bytes);
      resolvedSize = resolvedSize || bytes.byteLength;
      downloadedFromStorage = true;
    }

    const systemPrompt = `You are an expert OCR and invoice extraction engine specialized in Indian clothing, garment, and textile wholesale tax invoices (including Tally Tax Invoices), purchase bills, and challans.
Analyze the provided PDF or image document and extract the invoice details in STRICT JSON matching the exact schema below.

Required JSON Schema:
{
  "supplier": {
    "business_name": "string or null (Seller/Supplier company name, NOT the Buyer/Consignee)",
    "name": "string or null (Supplier primary name or business name if no contact person)",
    "gstin": "string or null (Seller GSTIN/UIN, 15 chars if present)",
    "phone": "string or null",
    "email": "string or null",
    "state": "string or null (Seller state name, e.g. Assam)",
    "state_code": "string or null (Seller GST state code e.g. '18' — extract from 'State Code', 'Code', 'State Name : Assam, Code : 18', or first 2 digits of seller GSTIN)",
    "address": "string or null (Full seller address)"
  },
  "invoice": {
    "invoice_number": "string or null",
    "invoice_date": "YYYY-MM-DD or null",
    "po_number": "string or null (Buyer's Order No. if present)",
    "payment_terms": "string or null (Mode/Terms of Payment)",
    "due_date": "YYYY-MM-DD or null"
  },
  "financials": {
    "subtotal": 0.0,
    "discount": 0.0,
    "tax_amount": 0.0,
    "cgst": 0.0,
    "sgst": 0.0,
    "igst": 0.0,
    "additional_charges": 0.0,
    "grand_total": 0.0
  },
  "items": [
    {
      "raw_name": "string (Full product name)",
      "description": "string or null",
      "hsn_code": "string or null",
      "sku": "string or null",
      "size": "string or null (e.g. S30, 32, M, XL)",
      "colour": "string or null",
      "quantity": 1,
      "rate": 0.0,
      "discount": 0.0,
      "line_total": 0.0,
      "confidence": 0.95
    }
  ],
  "confidence_overall": 0.95
}

Extraction Rules:
1. Identify the SELLER/SUPPLIER (header/top-left issuer, e.g. "ASSAM KNITWARE"), NEVER confuse it with Buyer (Bill to) or Consignee (Ship to).
2. Tally / multi-size continuation rows: If row 1 shows a product title/design and size (e.g. "TSHIRT / PC MATTY WHITE RED DESIGN LITTLE TOTS / S30") and subsequent rows show only size codes (e.g. "S32", "S36", "S38") with HSN/qty/rate/amount, carry forward the parent product name, design/colour, and HSN onto each row and put each row's size into "size".
3. Extract CGST, SGST, IGST, and total tax_amount accurately. Set "additional_charges" to (tax_amount + any freight/packing/other charges) so that (subtotal - discount + additional_charges) equals grand_total.
4. Parse numbers as plain numeric values (no currency symbols or commas). Parse dates into YYYY-MM-DD (e.g. 28-Nov-26 -> 2026-11-28).
5. Extract the seller's GST state_code whether labeled as "State Code", "Code", "State Name : ..., Code : 18", or from the first 2 digits of the seller's GSTIN if not explicitly printed (do NOT use Buyer/Consignee state code).
6. Return ONLY valid JSON matching the schema above.`;

    const requestBody = JSON.stringify({
      contents: [
        {
          parts: [
            { text: systemPrompt },
            {
              inline_data: {
                mime_type: mimeType || "image/jpeg",
                data: base64Data,
              },
            },
          ],
        },
      ],
      generationConfig: {
        temperature: 0.1,
        response_mime_type: "application/json",
      },
    });

    async function invokeGemini(model: string): Promise<Response> {
      const cleanModel = model.replace(/^models\//, "");
      const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/${cleanModel}:generateContent?key=${geminiApiKey}`;
      return fetch(geminiUrl, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: requestBody,
      });
    }

    async function tryModelWithRetries(model: string): Promise<{ resp?: Response; status: number; errText: string }> {
      const retryDelays = [0, 1000];
      let status = 500;
      let errText = "";
      for (const delayMs of retryDelays) {
        if (delayMs > 0) {
          await new Promise((resolve) => setTimeout(resolve, delayMs));
        }
        const resp = await invokeGemini(model);
        if (resp.ok) {
          return { resp, status: resp.status, errText: "" };
        }
        status = resp.status;
        errText = await resp.text();
        if (status !== 503 && status !== 429) {
          break;
        }
      }
      return { status, errText };
    }

    const candidateModels = [
      "gemini-3.5-flash-lite",
      "gemini-3.5-flash",
      "gemini-3-flash-preview",
      "gemini-2.5-flash-lite",
      "gemini-2.5-flash",
      "gemini-2.5-pro",
      "gemini-2.0-flash",
    ];

    let geminiResponse: Response | null = null;
    let lastErrorStatus = 404;
    let lastErrorText = "";
    let primaryTransientStatus: number | null = null;
    let primaryTransientText = "";
    let hardAbort = false;

    for (const model of candidateModels) {
      const attempt = await tryModelWithRetries(model);
      if (attempt.resp) {
        geminiResponse = attempt.resp;
        break;
      }
      lastErrorStatus = attempt.status;
      lastErrorText = attempt.errText;
      if ((attempt.status === 503 || attempt.status === 429) && primaryTransientStatus === null) {
        primaryTransientStatus = attempt.status;
        primaryTransientText = attempt.errText;
      }
      if (!isModelRetryableOrSkip(attempt.status, attempt.errText)) {
        hardAbort = true;
        break;
      }
    }

    // Dynamic model discovery excluding TTS/audio/image/live/embedding models
    if (!geminiResponse && !hardAbort) {
      try {
        const listResp = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models?key=${geminiApiKey}`
        );
        if (listResp.ok) {
          const listJson = await listResp.json();
          const models = (listJson.models ?? []) as Array<{
            name?: string;
            supportedGenerationMethods?: string[];
          }>;
          const tried = new Set(candidateModels);
          const discoveredModels = models
            .map((m) => ({
              clean: (m.name ?? "").replace(/^models\//, ""),
              methods: m.supportedGenerationMethods ?? [],
            }))
            .filter(
              (m) =>
                m.methods.includes("generateContent") &&
                !tried.has(m.clean) &&
                isValidOcrModel(m.clean)
            )
            .sort((a, b) => modelPriorityScore(b.clean) - modelPriorityScore(a.clean));

          for (const candidate of discoveredModels.slice(0, 5)) {
            const attempt = await tryModelWithRetries(candidate.clean);
            if (attempt.resp) {
              geminiResponse = attempt.resp;
              break;
            }
            lastErrorStatus = attempt.status;
            lastErrorText = attempt.errText;
            if ((attempt.status === 503 || attempt.status === 429) && primaryTransientStatus === null) {
              primaryTransientStatus = attempt.status;
              primaryTransientText = attempt.errText;
            }
            if (!isModelRetryableOrSkip(attempt.status, attempt.errText)) {
              break;
            }
          }
        }
      } catch (_) {
        // Preserve prior error details if model listing fails
      }
    }

    if (!geminiResponse || !geminiResponse.ok) {
      const reportStatus = primaryTransientStatus ?? lastErrorStatus;
      const reportText = primaryTransientStatus ? primaryTransientText : lastErrorText;
      throw new Error(`Gemini API error (${reportStatus}): ${reportText}`);
    }

    const geminiJson = await geminiResponse.json();
    const rawContent = geminiJson.candidates?.[0]?.content?.parts?.[0]?.text;
    if (!rawContent) {
      throw new Error("Empty response returned from Gemini Vision API");
    }

    const extractedData = parseJsonResponse(rawContent);

    // Normalize supplier.state_code from 'state_code' / 'stateCode' / 'code' or seller GSTIN prefix
    if (extractedData.supplier && typeof extractedData.supplier === "object") {
      const sup = extractedData.supplier as Record<string, unknown>;
      const existingCode = String(sup.state_code ?? sup.stateCode ?? sup.code ?? "").trim();
      if (existingCode) {
        sup.state_code = existingCode;
      } else {
        const gstin = String(sup.gstin ?? "").trim();
        const match = gstin.match(/^(\d{2})/);
        if (match) {
          sup.state_code = match[1];
        }
      }
    }

    // Best-effort storage archive (guarantees PDF/image exists in 'purchase-bills' bucket)
    let archivedStoragePath = typeof storagePath === "string" ? storagePath.trim() : "";
    let publicUrl = "";
    if (supabase) {
      try {
        if (!downloadedFromStorage && base64Data) {
          const safeName = (originalFileName || "document.pdf")
            .toString()
            .trim()
            .replace(/\s+/g, "_");
          if (!archivedStoragePath || archivedStoragePath.startsWith("inline/")) {
            archivedStoragePath = `invoices/${Date.now()}_${safeName}`;
          }
          if (!rawFileBytes) {
            const binaryStr = atob(base64Data);
            const len = binaryStr.length;
            const bytes = new Uint8Array(len);
            for (let i = 0; i < len; i++) {
              bytes[i] = binaryStr.charCodeAt(i);
            }
            rawFileBytes = bytes;
          }
          await supabase.storage
            .from("purchase-bills")
            .upload(archivedStoragePath, rawFileBytes, {
              contentType: mimeType || "application/pdf",
              upsert: true,
            });
        }
        if (archivedStoragePath && !archivedStoragePath.startsWith("inline/")) {
          const { data: urlData } = supabase.storage
            .from("purchase-bills")
            .getPublicUrl(archivedStoragePath);
          publicUrl = urlData?.publicUrl ?? "";
        }
      } catch (storageErr) {
        console.error("Warning: Storage archive/url lookup failed:", storageErr);
      }
    }

    // Best-effort audit log insert (do not fail extraction if storagePath is empty or logging fails)
    let recordId: unknown = null;
    if (supabase) {
      try {
        const { data: record, error: dbError } = await supabase
          .from("purchase_bill_extractions")
          .insert({
            branch_id: branchId || null,
            storage_path: archivedStoragePath || `inline/${originalFileName || "document"}`,
            original_file_name: originalFileName || archivedStoragePath?.split("/").pop() || "document",
            mime_type: mimeType || "image/jpeg",
            file_size: resolvedSize,
            extraction_status: "extracted",
            extraction_data: extractedData,
            confidence_score: Number(extractedData.confidence_overall ?? 0.9),
          })
          .select("id")
          .single();

        if (dbError) {
          console.error("Warning: Failed to save extraction log row:", dbError);
        } else {
          recordId = record?.id ?? null;
        }
      } catch (logErr) {
        console.error("Warning: Extraction log insert error:", logErr);
      }
    }

    return new Response(
      JSON.stringify({
        success: true,
        extractionId: recordId,
        storagePath: archivedStoragePath,
        publicUrl,
        data: extractedData,
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 200,
      }
    );
  } catch (error: unknown) {
    const message = error instanceof Error
      ? error.message
      : "Internal server error during invoice extraction";
    return new Response(
      JSON.stringify({
        success: false,
        error: message,
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 400,
      }
    );
  }
});
