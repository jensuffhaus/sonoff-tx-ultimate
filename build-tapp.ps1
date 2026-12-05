# TX Ultimate TAPP Builder
# Packages all .be files into txultimate.tapp for deployment
# Usage: .\build-tapp.ps1
# From CMD: powershell -ExecutionPolicy Bypass -File build-tapp.ps1

$ErrorActionPreference = "Stop"

# Configuration
$ProjectName = "txultimate"
$SourceDir = "src"
$OutputDir = "dist"
$OutputFile = "$OutputDir\$ProjectName.tapp"
$TempZip = "$OutputDir\$ProjectName.zip"

Write-Host "TX Ultimate TAPP Builder" -ForegroundColor Cyan
Write-Host "========================" -ForegroundColor Cyan
Write-Host ""

# Create output directory if it doesn't exist
if (!(Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir | Out-Null
}

# Get all .be files in src directory (excluding Old folder)
$BeFiles = Get-ChildItem -Path $SourceDir -Filter "*.be" -File | Where-Object { $_.DirectoryName -notmatch "\\Old$" }

if ($BeFiles.Count -eq 0) {
    Write-Host "Error: No .be files found in $SourceDir directory!" -ForegroundColor Red
    exit 1
}

Write-Host "Found $($BeFiles.Count) Berry files to package:" -ForegroundColor Green
foreach ($file in $BeFiles) {
    Write-Host "  - $($file.Name)" -ForegroundColor Gray
}
Write-Host ""

# Remove old files if they exist
if (Test-Path $OutputFile) {
    Write-Host "Removing old $OutputFile..." -ForegroundColor Yellow
    Remove-Item $OutputFile -Force
}

if (Test-Path $TempZip) {
    Write-Host "Removing old $TempZip..." -ForegroundColor Yellow
    Remove-Item $TempZip -Force
}

# Create ZIP archive with all .be files
Write-Host "Creating archive..." -ForegroundColor Cyan
try {
    # Manual ZIP creation to ensure NO compression (Store method)
    # .NET's ZipArchive ignores NoCompression, so we write ZIP format directly
    
    # CRC32 calculation function
    function Get-CRC32 {
        param([byte[]]$bytes)
        
        $crc = 0xFFFFFFFF
        foreach ($b in $bytes) {
            $crc = $crc -bxor $b
            for ($i = 0; $i -lt 8; $i++) {
                if (($crc -band 1) -eq 1) {
                    $crc = ($crc -shr 1) -bxor 0xEDB88320
                } else {
                    $crc = $crc -shr 1
                }
            }
        }
        # Return as uint32, handle negative values
        $result = $crc -bxor 0xFFFFFFFF
        if ($result -lt 0) {
            $result = $result + 0x100000000
        }
        return [uint32]$result
    }
    
    $zipStream = [System.IO.File]::Create($TempZip)
    $writer = [System.IO.BinaryWriter]::new($zipStream)
    
    $centralDirectory = @()
    $currentOffset = 0
    
    foreach ($file in $BeFiles) {
        $entryName = $file.Name
        Write-Host "  Adding: $entryName" -ForegroundColor Gray
        
        $fileBytes = [System.IO.File]::ReadAllBytes($file.FullName)
        $fileSize = $fileBytes.Length
        $nameBytesutf8 = [System.Text.Encoding]::UTF8.GetBytes($entryName)
        $nameLength = $nameBytesutf8.Length
        
        # Calculate CRC32
        $crc32 = Get-CRC32 $fileBytes
        
        # Local file header
        $writer.Write([uint32]0x04034b50)  # Local file header signature
        $writer.Write([uint16]20)          # Version needed to extract (2.0)
        $writer.Write([uint16]0)           # General purpose bit flag
        $writer.Write([uint16]0)           # Compression method (0 = stored/uncompressed)
        $writer.Write([uint16]0)           # File last modification time
        $writer.Write([uint16]0)           # File last modification date
        $writer.Write([uint32]$crc32)      # CRC-32
        $writer.Write([uint32]$fileSize)   # Compressed size
        $writer.Write([uint32]$fileSize)   # Uncompressed size
        $writer.Write([uint16]$nameLength) # File name length
        $writer.Write([uint16]0)           # Extra field length
        $writer.Write($nameBytesutf8)      # File name
        $writer.Write($fileBytes)          # File data
        
        # Store info for central directory
        $centralDirectory += @{
            Name = $nameBytesutf8
            NameLength = $nameLength
            CRC32 = $crc32
            Size = $fileSize
            Offset = $currentOffset
        }
        
        $currentOffset += 30 + $nameLength + $fileSize
    }
    
    # Write central directory
    $centralDirStart = $currentOffset
    $centralDirSize = 0
    
    foreach ($entry in $centralDirectory) {
        $writer.Write([uint32]0x02014b50)    # Central directory file header signature
        $writer.Write([uint16]20)            # Version made by
        $writer.Write([uint16]20)            # Version needed to extract
        $writer.Write([uint16]0)             # General purpose bit flag
        $writer.Write([uint16]0)             # Compression method (0 = stored)
        $writer.Write([uint16]0)             # File last modification time
        $writer.Write([uint16]0)             # File last modification date
        $writer.Write([uint32]$entry.CRC32)  # CRC-32
        $writer.Write([uint32]$entry.Size)   # Compressed size
        $writer.Write([uint32]$entry.Size)   # Uncompressed size
        $writer.Write([uint16]$entry.NameLength) # File name length
        $writer.Write([uint16]0)             # Extra field length
        $writer.Write([uint16]0)             # File comment length
        $writer.Write([uint16]0)             # Disk number start
        $writer.Write([uint16]0)             # Internal file attributes
        $writer.Write([uint32]0)             # External file attributes
        $writer.Write([uint32]$entry.Offset) # Relative offset of local header
        $writer.Write($entry.Name)           # File name
        
        $centralDirSize += 46 + $entry.NameLength
    }
    
    # End of central directory record
    $writer.Write([uint32]0x06054b50)           # End of central directory signature
    $writer.Write([uint16]0)                    # Number of this disk
    $writer.Write([uint16]0)                    # Disk where central directory starts
    $writer.Write([uint16]$centralDirectory.Count) # Number of central directory records on this disk
    $writer.Write([uint16]$centralDirectory.Count) # Total number of central directory records
    $writer.Write([uint32]$centralDirSize)      # Size of central directory
    $writer.Write([uint32]$centralDirStart)     # Offset of start of central directory
    $writer.Write([uint16]0)                    # ZIP file comment length
    
    $writer.Close()
    $zipStream.Close()
    
    Write-Host "Archive created successfully!" -ForegroundColor Green
}
catch {
    Write-Host "Error creating archive: $_" -ForegroundColor Red
    if ($writer) { $writer.Close() }
    if ($zipStream) { $zipStream.Close() }
    exit 1
}

# Rename .zip to .tapp
Write-Host "Renaming to .tapp format..." -ForegroundColor Cyan
Move-Item -Path $TempZip -Destination $OutputFile -Force

# Verify the file was created
if (Test-Path $OutputFile) {
    $fileSize = (Get-Item $OutputFile).Length
    $fileSizeKB = [math]::Round($fileSize / 1KB, 2)
    
    Write-Host ""
    Write-Host "SUCCESS!" -ForegroundColor Green
    Write-Host "========" -ForegroundColor Green
    Write-Host "Package created: $OutputFile" -ForegroundColor White
    Write-Host "Size: $fileSizeKB KB" -ForegroundColor White
    Write-Host ""
    Write-Host "To deploy:" -ForegroundColor Cyan
    Write-Host "  1. Upload $OutputFile to your Tasmota device filesystem" -ForegroundColor White
    Write-Host "  2. Reboot the device" -ForegroundColor White
    Write-Host "  3. Your settings in txultimate.json will be preserved" -ForegroundColor White
}
else {
    Write-Host "Error: Failed to create $OutputFile" -ForegroundColor Red
    exit 1
}
